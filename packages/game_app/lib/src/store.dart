import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Small named JSON files. A file is written beside the old one and then swapped in, so a phone that loses power
/// keeps either the old or the new version, never half of one.
class JsonStore {
  JsonStore(this.folder);
  final Directory folder;
  final _queue = <String, Future<void>>{};

  File _file(String name) {
    if (!RegExp(r'^[a-z0-9_\-/]+$').hasMatch(name)) throw ArgumentError.value(name, 'name');
    return File('${folder.path}/$name.json');
  }

  /// Null when there is no such file or it is damaged.
  Future<Map<String, Object?>?> read(String name) async {
    await _queue[name];
    try {
      return jsonDecode(await _file(name).readAsString()) as Map<String, Object?>;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Writes to one file happen in the order they were asked for.
  Future<void> write(String name, Map<String, Object?> value) {
    final text = jsonEncode(value), file = _file(name);
    return _after(name, () async {
      await file.parent.create(recursive: true);
      final next = File('${file.path}.new');
      await next.writeAsString(text, flush: true);
      await next.rename(file.path);
    });
  }

  Future<void> delete(String name) => _after(name, () async {
    final f = _file(name);
    if (await f.exists()) await f.delete();
  });

  /// The names under [group], newest first.
  Future<List<String>> list(String group) async {
    final d = Directory('${folder.path}/$group');
    if (!await d.exists()) return [];
    final names = [
      await for (final f in d.list())
        if (f is File && f.path.endsWith('.json')) '$group/${f.uri.pathSegments.last.replaceAll('.json', '')}',
    ];
    return names..sort((a, b) => b.compareTo(a));
  }

  /// Completes when everything asked for so far is on disk.
  Future<void> settled() async {
    await Future.wait(_queue.values.toList());
  }

  Future<void> _after(String name, Future<void> Function() work) {
    final before = _queue[name] ?? Future<void>.value();
    final now = before.then((_) => work(), onError: (Object _) => work());
    _queue[name] = now.catchError((Object _) {});
    return now;
  }
}
