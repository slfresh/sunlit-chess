import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';

import 'store.dart';

/// Groups of Lichess themes, in words a beginner understands.
enum PuzzleTheme {
  any('All', {}),
  mate('Checkmate', {'mate', 'mateIn1', 'mateIn2', 'mateIn3', 'mateIn4', 'mateIn5'}),
  fork('Fork', {'fork'}),
  pin('Pin and skewer', {'pin', 'skewer'}),
  discovered('Discovered attack', {'discoveredAttack', 'discoveredCheck', 'doubleCheck'}),
  sacrifice('Sacrifice', {'sacrifice'}),
  defence('Defence', {'defensiveMove'}),
  endgame('Endgame', {'endgame'});

  const PuzzleTheme(this.title, this.tags);
  final String title;
  final Set<String> tags;

  bool fits(Puzzle p) => tags.isEmpty || p.themes.any(tags.contains);
}

/// The opponent plays the first of [moves]; the player finds every second one after that.
@immutable
class Puzzle {
  const Puzzle({
    required this.id,
    required this.fen,
    required this.moves,
    required this.rating,
    this.themes = const {},
  });
  final String id, fen;
  final List<NormalMove> moves;
  final int rating;
  final Set<String> themes;

  /// One line of a puzzle file: id, fen, moves, rating and themes, with commas between.
  static Puzzle? parse(String line) {
    final f = line.split(',');
    if (f.length != 5) return null;
    final rating = int.tryParse(f[3]);
    if (rating == null) return null;
    try {
      final moves = [for (final m in f[2].split(' ')) NormalMove.fromUci(m)];
      if (moves.length < 2 || moves.length.isOdd) return null;
      return Puzzle(id: f[0], fen: f[1], moves: moves, rating: rating, themes: f[4].split(' ').toSet());
    } on Object {
      return null;
    }
  }
}

/// All puzzles, sorted by rating and cut into files, so that only a small part is ever in memory.
///
/// `index.json` holds the lowest rating of every file: {"files": [400, 520, ...]}. File n is `n.gz`.
class PuzzleLibrary {
  PuzzleLibrary(this._load);
  final Future<ByteData> Function(String name) _load;
  List<int>? _starts;
  final _files = <int, List<Puzzle>>{};

  Future<List<int>> _index() async =>
      _starts ??= ((jsonDecode(utf8.decode(_bytes(await _load('index.json')))) as Map)['files'] as List).cast<int>();

  static Uint8List _bytes(ByteData d) => d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);

  Future<List<Puzzle>> _file(int n) async {
    if (_files.remove(n) case final known?) return _files[n] = known;
    final text = utf8.decode(gzip.decode(_bytes(await _load('$n.gz'))));
    final list = [for (final line in const LineSplitter().convert(text)) ?Puzzle.parse(line)];
    if (_files.length >= 4) _files.remove(_files.keys.first);
    return _files[n] = list;
  }

  /// A puzzle near [rating] that is not in [seen]; the search widens until one is found. Null when all are done.
  Future<Puzzle?> next({
    required double rating,
    required PuzzleTheme theme,
    required Set<String> seen,
    Random? random,
  }) async {
    final starts = await _index();
    final home = max(0, starts.lastIndexWhere((s) => s <= rating));
    for (var step = 0; step < starts.length; step++) {
      for (final n in {home - step, home + step}.where((n) => n >= 0 && n < starts.length)) {
        final fits = [
          for (final p in await _file(n))
            if (theme.fits(p) && !seen.contains(p.id)) p,
        ]..sort((a, b) => (a.rating - rating).abs().compareTo((b.rating - rating).abs()));
        if (fits.isNotEmpty) return fits[(random ?? Random()).nextInt(min(20, fits.length))];
      }
    }
    return null;
  }
}

/// The player's puzzle strength and which puzzles they have had.
class PuzzleProgress extends ChangeNotifier {
  PuzzleProgress(this._store);
  final JsonStore _store;
  double rating = 1000;
  int solved = 0, tried = 0;
  final seen = <String>{};

  static const _name = 'puzzles';

  Future<void>? _loading;

  /// Nothing may be recorded before this is done, or the old progress is overwritten.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final j = await _store.read(_name);
    if (j == null) return;
    if (j['rating'] case final num r when r.isFinite) rating = r.toDouble().clamp(400, 3200);
    if (j['solved'] case final int n) solved = n;
    if (j['tried'] case final int n) tried = n;
    if (j['seen'] case final List<Object?> ids) seen.addAll(ids.whereType<String>());
    notifyListeners();
  }

  /// Returns how much the rating changed. It moves fast at first, to find the right level soon.
  int record(Puzzle p, {required bool right}) {
    final expected = 1 / (1 + pow(10, (p.rating - rating) / 400));
    final before = rating;
    rating = (rating + (tried < 15 ? 80 : 24) * ((right ? 1 : 0) - expected)).clamp(400, 3200);
    tried++;
    if (right) solved++;
    seen.add(p.id);
    _save();
    notifyListeners();
    return rating.round() - before.round();
  }

  /// Every puzzle can come again.
  void forgetSeen() {
    seen.clear();
    _save();
  }

  void _save() =>
      _store.write(_name, {'rating': rating, 'solved': solved, 'tried': tried, 'seen': seen.toList()}).ignore();
}
