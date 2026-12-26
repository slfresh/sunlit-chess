import 'package:dartchess/dartchess.dart';

import 'review.dart';

/// What a side wins in an engine line.
sealed class Prize {
  const Prize();
}

class PieceWon extends Prize {
  const PieceWon(this.role, {this.square, this.paid});
  final Role role;

  /// Where the piece stands. Null when it is not there yet on the board the player sees.
  final Square? square;

  /// The piece given for it.
  final Role? paid;
}

class PawnPromoted extends Prize {
  const PawnPromoted();
}

class MaterialWon extends Prize {
  const MaterialWon();
}

/// The sentences of `explainMove`, each one whole, because other languages order and bend their words differently.
/// A move comes ready to be shown, without the signs for check and mate.
abstract interface class ReviewWords {
  String get thatIsCheckmate;
  String get onlyLegalMove;
  String get knownOpeningMove;
  String get bestMoveHere;
  String get asGoodAsBest;

  /// [better] is the best move, where it is known.
  String goodMove({String? better});

  /// An inaccuracy, a mistake or a blunder for which no reason can be shown.
  String badMove(MoveLabel label, {String? better});

  String get endsInStalemate;
  String get nobodyCanWin;

  /// The move lets [side] mate in so many [moves].
  String letsMate(Side side, int moves);
  String wasCheckmate(String move);

  /// [side] could have mated in so many [moves], starting with [first] where that is known.
  String couldHaveMated(Side side, int moves, {String? first});

  String letsWin(Side side, Prize prize);

  /// [takes]: the move [best] itself takes something. Otherwise it only begins the line.
  String couldHaveWon(Side side, Prize prize, {required String best, required bool takes});
}

mixin class EnglishReviewWords implements ReviewWords {
  const EnglishReviewWords();

  @override
  String get thatIsCheckmate => 'That is checkmate.';
  @override
  String get onlyLegalMove => 'This was the only legal move.';
  @override
  String get knownOpeningMove => 'This is a well-known opening move.';
  @override
  String get bestMoveHere => 'This is the best move here.';
  @override
  String get asGoodAsBest => 'This is just about as good as the best move.';
  @override
  String goodMove({String? better}) =>
      better == null ? 'This is a good move.' : 'This is a good move, though $better was slightly better.';

  @override
  String badMove(MoveLabel label, {String? better}) {
    final verdict = switch (label) {
      MoveLabel.blunder => 'This is a serious mistake',
      MoveLabel.mistake => 'This is a mistake',
      _ => 'This is a small slip',
    };
    if (better == null) return '$verdict.';
    return '$verdict; $better was ${label == MoveLabel.blunder ? 'much better' : 'better'}.';
  }

  @override
  String get endsInStalemate => 'This is stalemate, so the game ends in a draw.';
  @override
  String get nobodyCanWin => 'Now neither side has enough pieces left to win.';
  @override
  String letsMate(Side side, int moves) => moves == 1
      ? 'This lets ${_name(side)} give checkmate on the next move.'
      : 'This lets ${_name(side)} force checkmate in $moves moves.';
  @override
  String wasCheckmate(String move) => '$move would have been checkmate.';

  @override
  String couldHaveMated(Side side, int moves, {String? first}) {
    final start = first == null ? '' : ', starting with $first';
    return '${_name(side)} could have forced checkmate in $moves ${moves == 1 ? 'move' : 'moves'}$start.';
  }

  @override
  String letsWin(Side side, Prize prize) => switch (prize) {
    PieceWon() => 'This lets ${_name(side)} win ${_piece(prize)}.',
    PawnPromoted() => 'This lets ${_name(side)} promote a pawn.',
    MaterialWon() => 'This lets ${_name(side)} win material.',
  };

  @override
  String couldHaveWon(Side side, Prize prize, {required String best, required bool takes}) {
    final how = takes ? ' with $best' : ', starting with $best';
    return switch (prize) {
      PieceWon() => '${_name(side)} could have won ${_piece(prize)}$how.',
      PawnPromoted() => '${_name(side)} could have promoted a pawn$how.',
      MaterialWon() => '${_name(side)} could have won material$how.',
    };
  }

  static String _name(Side side) => side == Side.white ? 'White' : 'Black';

  static String _piece(PieceWon won) {
    final what = switch (won.square) {
      final square? => 'the ${won.role.name} on ${square.name}',
      null => won.role == Role.queen ? 'the queen' : 'a ${won.role.name}',
    };
    return won.paid == null ? what : '$what for a ${won.paid!.name}';
  }
}
