import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import 'school.dart';

/// The chapters in the order they are shown.
const schoolChapters = ['pieces', 'rules', 'good-moves', 'tactics', 'mates', 'openings', 'endgames', 'famous'];

/// All lessons, read once when somebody opens the school.
class SchoolLibrary {
  SchoolLibrary([Future<String> Function(String name)? load])
    : _load = load ?? ((name) => rootBundle.loadString('packages/game_app/assets/school/$name.json', cache: false));
  final Future<String> Function(String name) _load;
  Future<List<Chapter>>? _chapters;

  Future<List<Chapter>> chapters() => _chapters ??= _read();

  Future<List<Chapter>> _read() async {
    try {
      return [for (final name in schoolChapters) Chapter.read(jsonDecode(await _load(name)) as Map<String, Object?>)];
    } on Object {
      _chapters = null; // The next visit tries again.
      rethrow;
    }
  }
}

/// Which lessons are done, and how well: 3 stars without a mistake or help.
class SchoolProgress extends ChangeNotifier {
  SchoolProgress(this._store);
  final JsonStore _store;
  final _stars = <String, int>{};

  static const _name = 'school';

  Future<void>? _loading;

  /// Nothing may be recorded before this is done, or the old progress is overwritten.
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final j = await _store.read(_name);
    if (j?['stars'] case final Map<String, Object?> stars) {
      for (final MapEntry(:key, :value) in stars.entries) {
        if (value is int) _stars[key] = value.clamp(1, 3);
      }
    }
    notifyListeners();
  }

  /// 0 when the lesson is not done.
  int stars(String lesson) => _stars[lesson] ?? 0;
  bool done(String lesson) => _stars.containsKey(lesson);

  /// A second visit never takes stars away.
  Future<void> record(String lesson, int stars) async {
    await load();
    if (stars <= this.stars(lesson)) return;
    _stars[lesson] = stars;
    notifyListeners();
    await _store.write(_name, {'stars': _stars});
  }

  /// The first lesson that is not done, or null when all are.
  Lesson? next(List<Chapter> chapters) => chapters.expand((c) => c.lessons).where((l) => !done(l.id)).firstOrNull;
}
