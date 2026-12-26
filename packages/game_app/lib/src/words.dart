import 'package:chess_core/chess_core.dart';
import 'package:dartchess/dartchess.dart';

import 'text/move_text.dart';
import 'text/texts.dart';

String timeWords(TimeControl? t) =>
    t == null ? texts.noClock : texts.clock(minutes: t.initial.inMinutes, seconds: t.increment.inSeconds);

/// 6:42, 1:02:09, and tenths under ten seconds so that the end can be felt coming.
String clockText(Duration d) {
  if (d < const Duration(seconds: 10)) {
    final tenths = d.inMilliseconds <= 0 ? 0 : (d.inMilliseconds + 99) ~/ 100;
    if (tenths < 100) return '0:0${tenths ~/ 10}.${tenths % 10}';
  }
  final s = (d.inMilliseconds + 999) ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}

/// The result as seen by [you], and why. [opponent] is null for a friend without a name.
(String, String) resultWords(GameResult r, Side you, String? opponent) {
  final won = r.winner == you;
  return (
    texts.resultTitle(won: r.winner == null ? null : won, opponent: opponent),
    texts.resultWhy(r.end, won: won, opponent: opponent),
  );
}

/// A move as it is said aloud: "knight takes f3, check".
String spokenMove(String san) => switch (MoveParts.of(san)) {
  final move? => texts.spokenMove(move),
  null => san,
};
