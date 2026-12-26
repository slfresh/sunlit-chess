import 'package:dartchess/dartchess.dart';

import 'texts.dart';

final _letter = RegExp('[KQRBN]'), _braces = RegExp(r'\{([^{}]*)\}');

/// A move as it is shown. Games keep their moves with the English letters, "Nf3"; a German reads "Sf3".
String moveText(String san) => san.replaceAllMapped(_letter, (m) => texts.pieceLetters[Role.fromChar(m[0]!)!]!);

/// A text in which moves stand as {Nf3}, ready to be shown.
String withMoves(String text) => text.replaceAllMapped(_braces, (m) => moveText(m[1]!));

/// A move taken apart, to be said aloud.
class MoveParts {
  const MoveParts._({
    required this.role,
    this.from = '',
    this.takes = false,
    this.to,
    this.promotion,
    this.castling,
    this.check = false,
    this.mate = false,
  });

  final Role role;

  /// What tells the piece from another one that could go there: a file, a row, both, or mostly nothing.
  final String from;
  final bool takes;

  /// Null only when castling.
  final Square? to;
  final Role? promotion;
  final CastlingSide? castling;

  /// Never both.
  final bool check, mate;

  static final _san = RegExp(r'^([KQRBN]?)([a-h]?[1-8]?)(x?)([a-h][1-8])(?:=([QRBN]))?$');

  /// Null when [san] is not a move.
  static MoveParts? of(String san) {
    final mate = san.endsWith('#'), check = san.endsWith('+'), s = san.replaceAll(RegExp('[+#]'), '');
    if (s == 'O-O' || s == 'O-O-O') {
      final side = s == 'O-O' ? CastlingSide.king : CastlingSide.queen;
      return MoveParts._(role: Role.king, castling: side, check: check, mate: mate);
    }
    final m = _san.firstMatch(s);
    if (m == null) return null;
    return MoveParts._(
      role: Role.fromChar(m[1]!) ?? Role.pawn,
      from: m[2]!,
      takes: m[3]!.isNotEmpty,
      to: Square.fromName(m[4]!),
      promotion: m[5] == null ? null : Role.fromChar(m[5]!),
      check: check,
      mate: mate,
    );
  }
}
