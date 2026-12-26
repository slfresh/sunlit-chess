import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:online_client/online_client.dart';
import 'package:review_core/review_core.dart';

import '../puzzles.dart';
import '../services.dart' show appName;
import '../theme.dart';
import '../why_not.dart';
import 'move_text.dart';
import 'texts.dart';

/// English. The sentences of the review and the words of the boards are in their own packages.
class TextsEn with EnglishReviewWords, EnglishBoardWords implements Texts {
  const TextsEn();

  static String _friend(String? name) => name ?? 'Your friend';

  // ---- the language ----

  @override
  String get languageCode => 'en';
  @override
  String get languageName => 'English';
  @override
  Map<Role, String> get pieceLetters => const {
    Role.king: 'K',
    Role.queen: 'Q',
    Role.rook: 'R',
    Role.bishop: 'B',
    Role.knight: 'N',
  };

  // ---- on several pages ----

  @override
  String sideName(Side side) => side == Side.white ? 'White' : 'Black';
  @override
  String get randomSide => 'Random';
  @override
  String get you => 'You';
  @override
  String get yourFriend => _friend(null);
  @override
  String get noClock => 'No clock';
  @override
  String clock({required int minutes, required int seconds}) =>
      seconds == 0 ? '$minutes min' : '$minutes min + $seconds sec';
  @override
  String get settings => 'Settings';
  @override
  String get tryAgain => 'Try again';
  @override
  String get back => 'Back';
  @override
  String get keepIt => 'Keep it';
  @override
  String get delete => 'Delete';
  @override
  String get hint => 'Hint';
  @override
  String get review => 'Review';
  @override
  String get howToPlay => 'How to play';
  @override
  String get puzzles => 'Puzzles';
  @override
  String get pastGames => 'Past games';
  @override
  String get privacyPolicy => 'Privacy policy';

  // ---- opponents ----

  @override
  String levelName(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Beginner',
    OpponentLevel.casual => 'Casual',
    OpponentLevel.club => 'Club',
    OpponentLevel.strongClub => 'Strong club',
    OpponentLevel.expert => 'Expert',
    OpponentLevel.maximum => 'Maximum',
  };
  @override
  String levelAbout(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Still learning. Often leaves pieces unprotected.',
    OpponentLevel.casual => 'Plays for fun. Sees simple threats, misses the rest.',
    OpponentLevel.club => 'Plays like a person at a chess club.',
    OpponentLevel.strongClub => 'A sharper club player who rarely gives anything away.',
    OpponentLevel.expert => 'Punishes most mistakes.',
    OpponentLevel.maximum => 'Full strength. Expect to lose.',
  };

  // ---- links that open the app ----

  @override
  String get linkNotComplete => 'This invite link is not complete. Ask your friend to send it again.';
  @override
  String get finishGameFirst => 'Finish this game first, then tap the link again.';

  // ---- home ----

  @override
  String get newToChess => 'New to chess? Learn it here';
  @override
  String continueAgainst(String opponent) => 'Continue against $opponent';
  @override
  String get playComputer => 'Play the computer';
  @override
  String get playFriend => 'Play a friend';

  // ---- new game ----

  @override
  String get newGame => 'New game';
  @override
  String get startNewGameQuestion => 'Start a new game?';
  @override
  String unfinishedWillBeDeleted(String opponent) => 'Your unfinished game against $opponent will be deleted.';
  @override
  String get startNew => 'Start new';
  @override
  String playAgainst(String opponent) => 'Play $opponent';
  @override
  String get opponentTitle => 'Opponent';
  @override
  String get youPlayTitle => 'You play';
  @override
  String get clockTitle => 'Clock';

  // ---- every game ----

  @override
  String get more => 'More';
  @override
  String get board3D => '3D board';
  @override
  String get board2D => '2D board';
  @override
  String get openingBoard => 'Opening the board';
  @override
  String yourTime(String time) => 'Your time $time';
  @override
  String opponentTime(String? opponent, String time) => "${_friend(opponent)}'s time $time";
  @override
  String youMoved(MoveParts move) => 'You: ${spokenMove(move)}.';
  @override
  String opponentMoved(String? opponent, MoveParts move) => '${_friend(opponent)}: ${spokenMove(move)}.';
  @override
  String sideMoved(Side side, MoveParts move) => '${sideName(side)}: ${spokenMove(move)}.';

  @override
  String spokenMove(MoveParts move) {
    final end = move.mate ? ', checkmate' : (move.check ? ', check' : '');
    if (move.castling case final side?) return 'castles ${side == CastlingSide.king ? 'king' : 'queen'} side$end';
    return [
          move.role.name,
          if (move.from.isNotEmpty) move.from,
          move.takes ? 'takes' : 'to',
          move.to!.name,
          if (move.promotion case final piece?) 'becomes a ${piece.name}',
        ].join(' ') +
        end;
  }

  @override
  String yourMove(Side you, {required bool check}) =>
      check ? '${sideName(you)}, you are in check' : '${sideName(you)}, your move';
  @override
  String get lookingBack => 'Looking back. Tap the board to return';
  @override
  String get takeBack => 'Take back';
  @override
  String get offerDraw => 'Offer a draw';
  @override
  String get claimDraw => 'Claim a draw';
  @override
  String get resign => 'Resign';
  @override
  String get resignQuestion => 'Resign this game?';
  @override
  String get choosePromotion => 'Choose a piece for your pawn';
  @override
  String promoteTo(Role role) => 'Promote to ${role.name}';

  @override
  String resultTitle({required bool? won, required String? opponent}) => switch (won) {
    null => 'Draw',
    true => 'You won',
    false => '${_friend(opponent)} won',
  };
  @override
  String resultWhy(GameEnd end, {required bool won, required String? opponent}) => switch (end) {
    GameEnd.checkmate => 'Checkmate',
    GameEnd.stalemate => 'Stalemate: no legal move, but no check',
    GameEnd.resignation => won ? '${_friend(opponent)} resigned' : 'You resigned',
    GameEnd.timeout => won ? '${_friend(opponent)} ran out of time' : 'You ran out of time',
    GameEnd.timeoutDraw => 'Time ran out, but there were too few pieces left to win',
    GameEnd.agreement => 'Agreed by both players',
    GameEnd.threefold || GameEnd.fivefold => 'The same position came up again and again',
    GameEnd.fiftyMoves => 'Fifty moves without a capture or pawn move',
    GameEnd.seventyFiveMoves => 'Seventy-five moves without a capture or pawn move',
    GameEnd.insufficientMaterial => 'Too few pieces left to win',
    GameEnd.abandoned => won ? '${_friend(opponent)} left the game' : 'The game was abandoned',
  };

  static String _piece(Role role) => const {
    Role.pawn: 'pawn',
    Role.knight: 'knight',
    Role.bishop: 'bishop',
    Role.rook: 'rook',
    Role.queen: 'queen',
    Role.king: 'king',
  }[role]!;

  @override
  String refusal(Refusal r) {
    String by() => 'the ${_piece(r.byRole!)} on ${r.by!.name}';
    String by_() => 'The ${_piece(r.byRole!)} on ${r.by!.name}';
    return switch (r.kind) {
      RefusalKind.kingsTouch => 'The other king is next to ${r.target!.name}. Two kings may never touch.',
      RefusalKind.kingGuarded => '${by_()} guards ${r.target!.name}.',
      RefusalKind.inCheck => 'Save your king first: ${by()} gives check.',
      RefusalKind.doubleCheck => 'Two pieces give check. Only the king can move.',
      RefusalKind.pinned => 'This piece protects your king from ${by()}.',
      RefusalKind.ownPiece => 'Your own piece stands there.',
      RefusalKind.blocked => 'The piece on ${r.at!.name} is in the way.',
      RefusalKind.pawnBlocked => 'The pawn is blocked. It cannot take straight ahead.',
      RefusalKind.pawnDiagonal => 'A pawn goes diagonally only to take a piece.',
      RefusalKind.pawnTwice => 'A pawn may go two squares only on its first move.',
      RefusalKind.enPassantLate => 'En passant works only right after the double step.',
      RefusalKind.castlingGone => 'No castling: the king or this rook has moved before.',
      RefusalKind.castlingNoRook => 'No castling: you have no rook in that corner.',
      RefusalKind.castlingBlocked => 'No castling yet: the piece on ${r.at!.name} is in the way.',
      RefusalKind.castlingInCheck => 'No castling out of check: ${by()} attacks the king.',
      RefusalKind.castlingThrough => 'No castling: ${by()} guards ${r.at!.name}.',
      RefusalKind.pattern => switch (r.role) {
        Role.pawn => 'A pawn moves straight ahead and takes diagonally.',
        Role.knight => 'A knight goes two squares straight and one to the side.',
        Role.bishop => 'A bishop moves only diagonally.',
        Role.rook => 'A rook moves only straight.',
        Role.queen => 'A queen moves straight or diagonally.',
        Role.king => 'A king moves one square at a time.',
      },
      RefusalKind.stuck when r.role == Role.king => 'The king has no safe square right now.',
      RefusalKind.stuck => 'This ${_piece(r.role)} cannot move right now.',
    };
  }

  // ---- a game against the computer ----

  @override
  String computerAt(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Computer, beginner level',
    OpponentLevel.casual => 'Computer, casual level',
    OpponentLevel.club => 'Computer, club level',
    OpponentLevel.strongClub => 'Computer, strong club level',
    OpponentLevel.expert => 'Computer, expert level',
    OpponentLevel.maximum => 'Computer, maximum level',
  };
  @override
  String thinking(String opponent) => '$opponent is thinking';
  @override
  String wantsToPlayOn(String opponent) => '$opponent wants to play on.';
  @override
  String stoppedThinking(String opponent) => '$opponent stopped thinking.';
  @override
  String foundNoMove(String opponent) => '$opponent could not find a move.';
  @override
  String opponentWillWin(String opponent) => '$opponent will win.';
  @override
  String get keepPlaying => 'Keep playing';
  @override
  String get noHint => 'No hint right now.';
  @override
  String hintFrom(Role piece, Square from) => 'Hint: look at your ${piece.name} on ${from.name}';
  @override
  String hintTo(Role piece, Square from, Square to) => 'Hint: ${piece.name} from ${from.name} to ${to.name}';

  // ---- past games ----

  @override
  String get noPastGames => 'Finished games appear here, ready to review.';
  @override
  String get deleteGame => 'Delete this game';
  @override
  String get deleteGameQuestion => 'Delete this game?';
  @override
  String get cannotBeBroughtBack => 'It cannot be brought back.';
  @override
  String get showOlderGames => 'Show older games';
  @override
  String pastGameTitle({required bool? won, required String? opponent}) {
    final name = opponent ?? 'your friend';
    return switch (won) {
      null => 'Draw with $name',
      true => 'You beat $name',
      false => 'You lost to $name',
    };
  }

  @override
  String pastGameAbout({required String date, required Side you, required int moves}) =>
      '$date, ${sideName(you)}, ${moves == 1 ? '1 move' : '$moves moves'}';

  // ---- review ----

  @override
  String reviewAgainst(String? opponent) => 'Review against ${opponent ?? 'your friend'}';
  @override
  String get goingThroughGame => 'Going through your game';
  @override
  String get reviewProgress => 'Review progress';
  @override
  String get reviewStopped => 'The review stopped. Try again.';
  @override
  String get startOfGame => 'The start of the game';
  @override
  String moveLabel(MoveLabel label) => switch (label) {
    MoveLabel.best => 'Best move',
    MoveLabel.good => 'Good move',
    MoveLabel.inaccuracy => 'Inaccuracy',
    MoveLabel.mistake => 'Mistake',
    MoveLabel.blunder => 'Blunder',
    MoveLabel.forced => 'Only move',
    MoveLabel.book => 'Opening',
  };
  @override
  String get checkingMove => 'Checking your move';
  @override
  String findBetterMove(Side side) => 'Find a better move for ${sideName(side)}.';
  @override
  String get thatIsBest => 'Yes, that is the best move.';
  @override
  String get worksAsWell => 'Good move. That works as well.';
  @override
  String get somethingBetter => 'There is something better. Try another move.';
  @override
  String get moveNotChecked => 'That move could not be checked. Try again.';
  @override
  String get showBetterMove => 'Show better move';
  @override
  String get hideBetterMove => 'Hide better move';
  @override
  String get stopTrying => 'Stop trying';
  @override
  String get tryMoveAgain => 'Try again';
  @override
  String get accuracy => 'Accuracy';
  @override
  String opponentColumn(String? opponent) => _friend(opponent);
  @override
  String get inaccuracies => 'Inaccuracies';
  @override
  String get mistakes => 'Mistakes';
  @override
  String get blunders => 'Blunders';
  @override
  String percent(int n) => '$n%';
  @override
  String spokenPercent(int n) => '$n percent';
  @override
  String whitesChance(int percent) => "White's chance of winning: $percent%";
  @override
  String get whitesChanceByMove => "White's chance of winning, move by move";
  @override
  String get firstPosition => 'First position';
  @override
  String get previousMove => 'Previous move';
  @override
  String get nextMove => 'Next move';
  @override
  String get lastPosition => 'Last position';

  // ---- puzzles ----

  @override
  String get kindOfPuzzle => 'Kind of puzzle';
  @override
  String puzzleTheme(PuzzleTheme theme) => switch (theme) {
    PuzzleTheme.any => 'All',
    PuzzleTheme.mate => 'Checkmate',
    PuzzleTheme.fork => 'Fork',
    PuzzleTheme.pin => 'Pin and skewer',
    PuzzleTheme.discovered => 'Discovered attack',
    PuzzleTheme.sacrifice => 'Sacrifice',
    PuzzleTheme.defence => 'Defence',
    PuzzleTheme.endgame => 'Endgame',
  };
  @override
  String get watchMove => 'Watch the move';
  @override
  String findBestMove(Side side) => 'Find the best move for ${sideName(side)}';
  @override
  String get goodKeepGoing => 'Good. Keep going';
  @override
  String get notThatOne => 'Not that one. Try again';
  @override
  String get solved => 'Solved';
  @override
  String get thisIsSolution => 'This is the solution';
  @override
  String get thatWasSolution => 'That was the solution';
  @override
  String get allPuzzlesDone => 'You have done every puzzle of this kind';
  @override
  String get puzzleNotOpened => 'The puzzle could not be opened';
  @override
  String puzzleRating(int rating, {int? change}) {
    final by = change == null || change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change)';
    return 'Your puzzle rating: $rating$by';
  }

  @override
  String get nextPuzzle => 'Next puzzle';
  @override
  String get startOver => 'Start over';
  @override
  String get solution => 'Solution';

  // ---- settings ----

  @override
  String get languageTitle => 'Language';
  @override
  String get automaticLanguage => 'Automatic';
  @override
  String get lookTitle => 'Look';
  @override
  String look(Look look) => switch (look) {
    Look.window => 'Window light',
    Look.porcelain => 'Porcelain and ink',
    Look.quarry => 'Quarry',
  };
  @override
  String get boardTitle => 'Board';
  @override
  String get detailTitle => '3D detail';
  @override
  String get detailAuto => 'Automatic';
  @override
  String get detailHigh => 'High';
  @override
  String get detailMedium => 'Medium';
  @override
  String get detailLow => 'Low';
  @override
  String get playingTitle => 'Playing';
  @override
  String get showTargets => 'Show where a piece can go';
  @override
  String get showCoordinates => 'Letters and numbers on the 2D board';
  @override
  String get alwaysQueen => 'In games, always promote to a queen';
  @override
  String get soundTitle => 'Sound and touch';
  @override
  String get sound => 'Sound';
  @override
  String get vibration => 'Vibration';

  // ---- the chess school ----

  @override
  String get learn => 'Learn';
  @override
  String get schoolTitle => 'Chess school';
  @override
  String get schoolNotOpened => 'The lessons could not be opened.';
  @override
  String get startHere => 'Start here';
  @override
  String get goOnHere => 'Your next lesson';
  @override
  String get allLessonsDone => 'You have done every lesson. Come back to any of them whenever you like.';
  @override
  String lessonsDone(int done, int all) => '$done of $all';
  @override
  String stars(int n) => n == 1 ? '1 star of 3' : '$n stars of 3';
  @override
  String lessonStep(int step, int all) => 'Step $step of $all';
  @override
  String get previousStep => 'One step back';
  @override
  String get lessonWrong => 'Not that one. Try again.';
  @override
  String get lessonRight => 'Right!';
  @override
  String get chooseShown => 'Choose one of the moves with an arrow.';
  @override
  String wouldBeTaken(Square square, Role by) => 'Careful: on ${square.name} the ${_piece(by)} would take you.';
  @override
  String get shownByArrow => 'The arrow shows the move. Play it.';
  @override
  String collected({required int moves, required int fewest}) => moves == fewest
      ? '${moves == 1 ? '1 move' : '$moves moves'}. Nobody can do it faster!'
      : '$moves moves. It is possible in $fewest.';
  @override
  String get startAgain => 'Start again';
  @override
  String get lessonDone => 'Lesson done!';
  @override
  String get lessonAgain => 'Once more';
  @override
  String get nextLesson => 'Next lesson';
  @override
  String get backToSchool => 'All lessons';
  @override
  String get practise => 'Practise with puzzles';

  // ---- how to play ----

  @override
  String howToTitle(HowTo part) => switch (part) {
    HowTo.aim => 'The aim',
    HowTo.pawn => 'Pawn',
    HowTo.knight => 'Knight',
    HowTo.bishop => 'Bishop',
    HowTo.rook => 'Rook',
    HowTo.queen => 'Queen',
    HowTo.king => 'King',
    HowTo.castling => 'Castling',
    HowTo.enPassant => 'En passant',
    HowTo.draws => 'Draws',
  };
  @override
  String howToText(HowTo part) => switch (part) {
    HowTo.aim =>
      'Attack the king so that it cannot escape. That is checkmate, and it ends the game. '
          'Here the rook attacks along the top row and every way out is blocked.',
    HowTo.pawn =>
      'Moves one square forward, or two from its first square. It takes diagonally. '
          'On the last row it becomes any piece you choose, usually a queen.',
    HowTo.knight =>
      'Jumps in an L: two squares one way and one to the side. It is the only piece that jumps over others.',
    HowTo.bishop => 'Moves diagonally, as far as it likes.',
    HowTo.rook => 'Moves in straight lines, as far as it likes.',
    HowTo.queen => 'Moves like a rook and a bishop together. It is your strongest piece.',
    HowTo.king => 'Moves one square in any direction, but never to an attacked square. Keep it safe.',
    HowTo.castling =>
      'Once in a game the king moves two squares towards a rook, and the rook jumps to its other side. '
          'Neither may have moved before, nothing may stand between them, and the king may not be in check, '
          'pass through check, or end in check.',
    HowTo.enPassant =>
      'When a pawn moves two squares and lands beside yours, you may take it as if it had moved only one. '
          'You can do this only on the very next move.',
    HowTo.draws =>
      'Nobody wins when a player who is not in check has no legal move (stalemate, shown here), when too few pieces '
          'are left, when the same position comes three times, or after fifty moves without a capture or pawn move.',
  };

  // ---- about ----

  @override
  String get about => 'About';
  @override
  String get aboutLicence =>
      '$appName is free and open source under the GNU General Public License, version 3. '
      'You may use, study, share and change its code. It comes without any warranty. '
      'The name, the logo and the artwork are not part of that licence. '
      'You may pass the artwork on unchanged together with the app.';
  @override
  String get sourceCode => 'Source code';
  @override
  String get enginesTitle => 'Chess engines';
  @override
  String get aboutEngines =>
      'Stockfish and Fairy-Stockfish, by the Stockfish developers and Fabian Fichter (GPL 3).\n'
      'Leela Chess Zero, by the LCZero authors (GPL 3).\n'
      'Maia, a network that plays like people, by the Maia Chess project (GPL 3).';
  @override
  String get rulesTitle => 'Rules and formulas';
  @override
  String get aboutRules =>
      'Chess rules by dartchess, from the Lichess project (GPL 3). '
      'The accuracy numbers in the review follow the method Lichess has published.';
  @override
  String get aboutPuzzles => 'Chosen from the free puzzle collection of lichess.org (CC0).';
  @override
  String get privacyTitle => 'Privacy';
  @override
  String get aboutPrivacy =>
      'Games against the computer, puzzles, lessons, reviews and settings stay on this phone. '
      'Games with friends go through our server in Germany, which keeps the name and picture you picked, '
      'a random player number and the moves. Finished friend games are deleted there after 30 days. '
      'If your phone makes backups, they contain your games, reviews and your progress in puzzles and lessons.';
  @override
  String get allLicences => 'All licences';

  // ---- friend games: the player ----

  @override
  String get chooseYourPlayer => 'Choose your player';
  @override
  String get yourPlayer => 'Your player';
  @override
  String get howFriendSeesYou => 'This is how your friend sees you. No sign-up needed.';
  @override
  String get howFriendSeesYouInvited =>
      'A friend invites you to a game. First choose how your friend sees you. No sign-up needed.';
  @override
  String get playerGone => 'Your online player no longer exists. Continue to make a new one.';
  @override
  String get nameTitle => 'Name';
  @override
  String get otherNames => 'Other names';
  @override
  String get pictureTitle => 'Picture';
  @override
  String avatar(String name) => name;
  @override
  String get save => 'Save';
  @override
  String get next => 'Continue';
  @override
  String get serverKeeps =>
      'Your player and your friend games are kept on our server in Germany. Your friend also sees whether you are '
      'connected. A player that is not used for 12 months is deleted.';
  @override
  String get yourDataTitle => 'Your data';
  @override
  String get deletionCodeAbout =>
      'With this code you can delete your online data from the web, even without this phone. '
      'Keep it somewhere safe and do not share it.';
  @override
  String get deleteOnlineData => 'Delete my online data';
  @override
  String get deleteOnlineDataQuestion => 'Delete your online data?';
  @override
  String deleteOnlineDataAbout({required bool openGame}) =>
      'Your online player is erased from the server, and your name and picture are taken out of your friend games '
      'there. Your friend can still see the moves for up to 30 days and keeps finished games on their own phone. '
      'Games on this phone stay. '
      '${!openGame ? '' : 'A friend game that is still running is lost. Open your last game first if you want to keep it. '}'
      'This cannot be undone.';
  @override
  String get playerNotOpened =>
      'This phone could not open your saved player. '
      'If this keeps happening, start with a new one. Games on this phone stay.';
  @override
  String oldPlayerDeleted(String page) =>
      'The old player on the server is deleted by itself after 12 months without friend games. '
      'With its deletion code you can delete it now on the web page $page.';
  @override
  String get startWithNewPlayer => 'Start with a new player';
  @override
  String get wentWrongHere => 'Something went wrong on this phone. Please try again.';

  /// The same words as in the logs.
  @override
  String onlineError(OnlineError error) => error.message;

  // ---- friend games: the invite ----

  @override
  String get change => 'Change';
  @override
  String get openGameTitle => 'Your open game';
  @override
  String get continueGame => 'Continue';
  @override
  String get inviteFriendTitle => 'Invite a friend';
  @override
  String get sendInviteLink => 'Send an invite link';
  @override
  String get howInvitesWork =>
      'Choose WhatsApp or any other app, then come back here. The game starts when you are both in the app.';
  @override
  String get invitedTitle => 'Did a friend invite you?';
  @override
  String get tapLinkInMessage => 'Tap the link in your friend\'s message.';
  @override
  String get haveCode => 'I have a code';
  @override
  String get inviteCode => 'Invite code';
  @override
  String get join => 'Join';
  @override
  String get codeNotComplete => 'An invite code has 8 letters and numbers.';
  @override
  String inviteByLink(Uri link) => 'Play chess with me in $appName. Tap the link to start:\n$link';
  @override
  String inviteByCode(String code) => 'Play chess with me. Type this code in $appName: $code';
  @override
  String get waitingForFriend => 'Waiting for your friend';
  @override
  String get howToSendLink =>
      'Send the link to one friend and come back here. The game starts as soon as your friend has tapped it and you are '
      'both in the app. The link works for 24 hours.';
  @override
  String get sendLink => 'Send the link';
  @override
  String get copyLink => 'Copy the link';
  @override
  String get copied => 'Copied';
  @override
  String linkFails(String code) => 'If the link does not open the app, your friend can type this code: $code';
  @override
  String linkFailsSpoken(String code) => 'If the link does not open the app, your friend can type the code $code';
  @override
  String get cancelInvite => 'Cancel the invite';
  @override
  String get friendsInvite => 'Your friend\'s invite';
  @override
  String wantsToPlay(String? friend) => '${_friend(friend)} wants to play chess with you';
  @override
  String youPlay(Side side) => 'You play ${sideName(side)}';
  @override
  String clockEach({required int minutes, required int seconds}) => '${clock(minutes: minutes, seconds: seconds)} each';
  @override
  String get ownInviteCancelled => 'The invite you have sent yourself is then cancelled.';
  @override
  String get play => 'Play';
  @override
  String get friendInOtherGame => 'A friend is already in your other game. Play that one first.';
  @override
  String get inviteGoneOtherGame => 'This invite is no longer there. But you have another friend game open.';
  @override
  String get goToOtherGame => 'Go to my other game';
  @override
  String get alreadyPlayed => 'You have already played this game.';

  // ---- friend games: the game ----

  @override
  String get connecting => 'Connecting';
  @override
  String get noAnswerYet => 'There is no answer yet. Please check your connection.';
  @override
  String get noConnectionTrying => 'No connection right now. Trying again.';
  @override
  String get reconnecting => 'Reconnecting';
  @override
  String get playHere => 'Play here instead';
  @override
  String get almostReady => 'Almost ready';
  @override
  String friendNotHere(String? friend) =>
      '${_friend(friend)} is not in the app right now. The game starts as soon as you are both here.';
  @override
  String get writeToFriend =>
      'The app sends no messages. Write to your friend: "I am ready, open $appName." '
      'You can leave this page and come back.';
  @override
  String get leaveGame => 'Leave this game';
  @override
  String get notConnected => 'Not connected right now';
  @override
  String waitingFor(String? friend, {required Side you}) => '${sideName(you)}, waiting for ${_friend(friend)}';
  @override
  String offersDraw(String? friend) => '${_friend(friend)} offers a draw';
  @override
  String get drawOffered => 'Draw offered';
  @override
  String friendAway(String? friend, {required int seconds}) =>
      '${_friend(friend)} is away. You can claim the win in $seconds s';
  @override
  String friendAwaySpoken(String? friend) => '${_friend(friend)} is away. You can claim the win after one minute.';
  @override
  String friendStillAway(String? friend) => '${_friend(friend)} is still away. You can claim the win now';
  @override
  String wantsRematch(String? friend) => '${_friend(friend)} wants a rematch';
  @override
  String get rematch => 'Rematch';
  @override
  String get rematchAsked => 'Asked';
  @override
  String get accept => 'Accept';
  @override
  String get acceptRematch => 'Accept the rematch';
  @override
  String get acceptDraw => 'Accept the draw';
  @override
  String get decline => 'Decline';
  @override
  String get declineDraw => 'Decline the draw';
  @override
  String get claimWin => 'Claim win';
  @override
  String get claimWinSpoken => 'Claim the win';
  @override
  String get no => 'No';
}
