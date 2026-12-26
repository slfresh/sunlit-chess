import 'package:chess_core/chess_core.dart';
import 'package:dartchess/dartchess.dart';

String timeWords(TimeControl? t) {
  if (t == null) return 'No clock';
  final m = t.initial.inMinutes, s = t.increment.inSeconds;
  return s == 0 ? '$m min' : '$m min + $s sec';
}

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

String colourName(Side s) => s == Side.white ? 'White' : 'Black';

/// The result as seen by [you], and why.
(String, String) resultWords(GameResult r, Side you, String opponent) {
  final won = r.winner == you;
  final title = r.winner == null ? 'Draw' : (won ? 'You won' : '$opponent won');
  final why = switch (r.end) {
    GameEnd.checkmate => 'Checkmate',
    GameEnd.stalemate => 'Stalemate: no legal move, but no check',
    GameEnd.resignation => won ? '$opponent resigned' : 'You resigned',
    GameEnd.timeout => won ? '$opponent ran out of time' : 'You ran out of time',
    GameEnd.timeoutDraw => 'Time ran out, but there were too few pieces left to win',
    GameEnd.agreement => 'Agreed by both players',
    GameEnd.threefold || GameEnd.fivefold => 'The same position came up again and again',
    GameEnd.fiftyMoves => 'Fifty moves without a capture or pawn move',
    GameEnd.seventyFiveMoves => 'Seventy-five moves without a capture or pawn move',
    GameEnd.insufficientMaterial => 'Too few pieces left to win',
    GameEnd.abandoned => won ? '$opponent left the game' : 'The game was abandoned',
  };
  return (title, why);
}

/// A move the way it is said aloud, for screen readers: 'Nxf3+' is 'knight takes f3, check'.
String spokenMove(String san) {
  final end = san.endsWith('#') ? ', checkmate' : (san.endsWith('+') ? ', check' : '');
  final s = san.replaceAll(RegExp('[+#]'), '');
  if (s == 'O-O') return 'castles king side$end';
  if (s == 'O-O-O') return 'castles queen side$end';
  const names = {'K': 'king', 'Q': 'queen', 'R': 'rook', 'B': 'bishop', 'N': 'knight'};
  final m = RegExp(r'^([KQRBN]?)([a-h]?[1-8]?)(x?)([a-h][1-8])(?:=([QRBN]))?$').firstMatch(s);
  if (m == null) return san;
  return [
        names[m[1]] ?? 'pawn',
        if (m[2]!.isNotEmpty) m[2]!,
        m[3]!.isEmpty ? 'to' : 'takes',
        m[4]!,
        if (m[5] != null) 'becomes a ${names[m[5]]}',
      ].join(' ') +
      end;
}
