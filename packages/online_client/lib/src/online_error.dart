/// What went wrong, with a sentence the app can show.
enum OnlineError {
  // The request or the connection.
  badRequest('bad_request', 'Something in this request is not right. Please update the app and try again.'),
  unauthorized('unauthorized', 'Your online player is no longer there. You can make a new one at any time.'),
  notFound('not_found', 'This game or invite is no longer there. Invites last 24 hours.'),
  ownInvite('own_invite', 'This is your own invite. Send it to a friend to play.'),
  inviteUsed('invite_used', 'Somebody has already joined with this invite. Ask your friend for a new one.'),
  alreadyStarted('already_started', 'The game has started. You can resign instead.'),
  tooLarge('too_large', 'Something in this request is not right. Please update the app and try again.'),
  rateLimited('rate_limited', 'That was a lot at once. Please wait a minute.'),
  unavailable('unavailable', 'The game server is not answering. Please try again in a moment.'),
  offline('', 'There is no connection right now.'),
  replaced('', 'This game is open on another screen.'),
  closed('', 'The game was closed.'),

  // A command in a live game.
  gameOver('game_over', 'The game is already over.'),
  notStarted('not_started', 'The game has not started yet.'),
  stale('stale', 'The game has moved on.'),
  outOfOrder('out_of_order', 'The game is not that far yet.'),
  notYourTurn('not_your_turn', 'It is your friend\'s turn.'),
  illegalMove('illegal_move', 'That move is not allowed here.'),
  noOffer('no_offer', 'There is no offer to answer any more.'),
  offerTooSoon('offer_too_soon', 'You can offer a draw again after your next move.'),
  noClaim('no_claim', 'That cannot be claimed right now.'),
  notFinished('not_finished', 'The game is still going on.'),
  opponentGone('opponent_gone', 'Your friend has left online play.');

  const OnlineError(this.code, this.message);

  /// The name in the protocol. Empty for what only the phone can know.
  final String code;
  final String message;

  static OnlineError fromCode(Object? code) =>
      values.firstWhere((e) => e.code.isNotEmpty && e.code == code, orElse: () => unavailable);
}

class OnlineException implements Exception {
  const OnlineException(this.error);
  final OnlineError error;

  @override
  String toString() => 'OnlineException(${error.name}): ${error.message}';
}
