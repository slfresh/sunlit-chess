import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:game_app/src/puzzles.dart';

/// The puzzles that ship with the app. Made by tools/puzzles/build.mjs.
void main() {
  final folder = Directory('../../apps/mobile/assets/puzzles');

  test('every puzzle can be played to its end', () {
    final starts = ((jsonDecode(File('${folder.path}/index.json').readAsStringSync()) as Map)['files'] as List)
        .cast<int>();
    final ids = <String>{}, themes = <PuzzleTheme, int>{};
    var last = 0, lines = 0;
    for (var n = 0; n < starts.length; n++) {
      final text = utf8.decode(gzip.decode(File('${folder.path}/$n.gz').readAsBytesSync()));
      for (final (i, line) in const LineSplitter().convert(text).indexed) {
        lines++;
        final p = Puzzle.parse(line);
        expect(p, isNotNull, reason: line);
        if (i == 0) expect(p!.rating, starts[n]);
        expect(p!.rating, greaterThanOrEqualTo(last), reason: 'sorted by rating');
        last = p.rating;
        expect(ids.add(p.id), isTrue, reason: 'twice: ${p.id}');
        for (final t in PuzzleTheme.values) {
          if (t.fits(p)) themes.update(t, (n) => n + 1, ifAbsent: () => 1);
        }
        Position position = Chess.fromSetup(Setup.parseFen(p.fen));
        for (final m in p.moves) {
          if (!position.isLegal(m)) fail('${p.id}: ${m.uci} is not legal in ${position.fen}');
          position = position.playUnchecked(m);
        }
        if (p.themes.contains('mate')) expect(position.isCheckmate, isTrue, reason: '${p.id} should end in mate');
      }
    }
    expect(lines, greaterThan(90000));
    for (final t in PuzzleTheme.values) {
      expect(themes[t], greaterThan(1000), reason: t.title);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
