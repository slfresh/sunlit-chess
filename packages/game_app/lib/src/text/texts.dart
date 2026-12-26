import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:online_client/online_client.dart';
import 'package:review_core/review_core.dart';

import '../puzzles.dart';
import '../theme.dart';
import '../why_not.dart';
import 'move_text.dart';
import 'texts_en.dart';

Texts _texts = const TextsEn();

/// Every text of the app in the language of now. Read it at the moment a text is shown and never keep the text: the
/// language can change while the app runs.
Texts get texts => _texts;
set texts(Texts t) {
  _texts = t;
  boardWords = t;
}

/// The parts of "How to play".
enum HowTo { aim, pawn, knight, bishop, rook, queen, king, castling, enPassant, draws }

/// Everything a player can read or a screen reader can say, once for each language. See docs/TEXTS.md.
///
/// A method gets values and gives a whole sentence, because languages bend and order their words differently. Where a
/// friend's name may be null, the friend is not known by name. The sentences of the review and the words of the boards
/// are in [ReviewWords] and [BoardWords].
abstract class Texts implements ReviewWords, BoardWords {
  // ---- the language ----

  /// As in a Locale: the dates and the texts of the lessons follow it.
  String get languageCode;

  /// What the language calls itself.
  String get languageName;

  /// The letters of the pieces in written moves.
  Map<Role, String> get pieceLetters;

  // ---- on several pages ----

  String sideName(Side side);
  String get randomSide;
  String get you;

  /// Stands where a friend's name would.
  String get yourFriend;
  String get noClock;
  String clock({required int minutes, required int seconds});
  String get settings;
  String get tryAgain;
  String get back;
  String get keepIt;
  String get delete;
  String get hint;
  String get review;
  String get howToPlay;
  String get puzzles;
  String get pastGames;
  String get privacyPolicy;

  // ---- opponents ----

  String levelName(OpponentLevel level);
  String levelAbout(OpponentLevel level);

  // ---- links that open the app ----

  String get linkNotComplete;
  String get finishGameFirst;

  // ---- home ----

  String get newToChess;
  String continueAgainst(String opponent);
  String get playComputer;
  String get playFriend;

  // ---- new game ----

  String get newGame;
  String get startNewGameQuestion;
  String unfinishedWillBeDeleted(String opponent);
  String get startNew;
  String playAgainst(String opponent);
  String get opponentTitle;
  String get youPlayTitle;
  String get clockTitle;

  // ---- every game ----

  String get more;
  String get board3D;
  String get board2D;
  String get openingBoard;

  /// The clocks for a screen reader. [time] is like 9:41.
  String yourTime(String time);
  String opponentTime(String? opponent, String time);

  /// The last move for a screen reader; the state of the game follows as a sentence of its own.
  String youMoved(MoveParts move);
  String opponentMoved(String? opponent, MoveParts move);
  String sideMoved(Side side, MoveParts move);
  String spokenMove(MoveParts move);

  String yourMove(Side you, {required bool check});
  String get lookingBack;
  String get takeBack;
  String get offerDraw;
  String get claimDraw;
  String get resign;
  String get resignQuestion;
  String get choosePromotion;
  String promoteTo(Role role);

  /// [won]: whether the player won. Null for a draw.
  String resultTitle({required bool? won, required String? opponent});
  String resultWhy(GameEnd end, {required bool won, required String? opponent});

  /// Why a move is not possible, in one short sentence or two. The fields of [r] that each kind has: see [RefusalKind].
  String refusal(Refusal r);

  // ---- a game against the computer ----

  String computerAt(OpponentLevel level);
  String thinking(String opponent);
  String wantsToPlayOn(String opponent);
  String stoppedThinking(String opponent);
  String foundNoMove(String opponent);
  String opponentWillWin(String opponent);
  String get keepPlaying;
  String get noHint;
  String hintFrom(Role piece, Square from);
  String hintTo(Role piece, Square from, Square to);

  // ---- past games ----

  String get noPastGames;
  String get deleteGame;
  String get deleteGameQuestion;
  String get cannotBeBroughtBack;
  String get showOlderGames;
  String pastGameTitle({required bool? won, required String? opponent});
  String pastGameAbout({required String date, required Side you, required int moves});

  // ---- review ----

  String reviewAgainst(String? opponent);
  String get goingThroughGame;
  String get reviewProgress;
  String get reviewStopped;
  String get startOfGame;
  String moveLabel(MoveLabel label);
  String get checkingMove;
  String findBetterMove(Side side);
  String get thatIsBest;
  String get worksAsWell;
  String get somethingBetter;
  String get moveNotChecked;
  String get showBetterMove;
  String get hideBetterMove;
  String get stopTrying;

  /// Try the move of the game again, not the review.
  String get tryMoveAgain;
  String get accuracy;

  /// Above the opponent's numbers.
  String opponentColumn(String? opponent);
  String get inaccuracies;
  String get mistakes;
  String get blunders;
  String percent(int n);
  String spokenPercent(int n);
  String whitesChance(int percent);
  String get whitesChanceByMove;
  String get firstPosition;
  String get previousMove;
  String get nextMove;
  String get lastPosition;

  // ---- puzzles ----

  String get kindOfPuzzle;
  String puzzleTheme(PuzzleTheme theme);
  String get watchMove;
  String findBestMove(Side side);
  String get goodKeepGoing;
  String get notThatOne;
  String get solved;
  String get thisIsSolution;
  String get thatWasSolution;
  String get allPuzzlesDone;
  String get puzzleNotOpened;

  /// [change] with the last puzzle, where there is one.
  String puzzleRating(int rating, {int? change});
  String get nextPuzzle;
  String get startOver;
  String get solution;

  // ---- settings ----

  String get languageTitle;
  String get automaticLanguage;
  String get lookTitle;
  String look(Look look);
  String get boardTitle;
  String get detailTitle;
  String get detailAuto;
  String get detailHigh;
  String get detailMedium;
  String get detailLow;
  String get playingTitle;
  String get showTargets;
  String get showCoordinates;
  String get alwaysQueen;
  String get soundTitle;
  String get sound;
  String get vibration;

  // ---- the chess school ----

  /// The button on the home page.
  String get learn;
  String get schoolTitle;
  String get schoolNotOpened;

  /// Above the title of the lesson that comes next.
  String get startHere;
  String get goOnHere;
  String get allLessonsDone;
  String lessonsDone(int done, int all);

  /// For screen readers: how well a lesson was done, 1 to 3.
  String stars(int n);

  /// For screen readers, at the bar on top of a lesson.
  String lessonStep(int step, int all);

  /// For screen readers.
  String get previousStep;
  String get lessonWrong;
  String get lessonRight;
  String get chooseShown;

  /// The player's piece could be taken on [square] by the piece [by].
  String wouldBeTaken(Square square, Role by);
  String get shownByArrow;

  /// After taking everything with one piece. [fewest] is the smallest possible number of moves, never more than [moves].
  String collected({required int moves, required int fewest});
  String get startAgain;
  String get lessonDone;
  String get lessonAgain;
  String get nextLesson;
  String get backToSchool;
  String get practise;

  // ---- how to play ----

  String howToTitle(HowTo part);
  String howToText(HowTo part);

  // ---- about ----

  String get about;
  String get aboutLicence;
  String get sourceCode;
  String get enginesTitle;
  String get aboutEngines;
  String get rulesTitle;
  String get aboutRules;
  String get aboutPuzzles;
  String get privacyTitle;
  String get aboutPrivacy;
  String get allLicences;

  // ---- friend games: the player ----

  String get chooseYourPlayer;
  String get yourPlayer;
  String get howFriendSeesYou;
  String get howFriendSeesYouInvited;
  String get playerGone;
  String get nameTitle;
  String get otherNames;
  String get pictureTitle;

  /// For screen readers. The names of the pictures are in onlineAvatars.
  String avatar(String name);
  String get save;

  /// Goes on to the next page.
  String get next;
  String get serverKeeps;
  String get yourDataTitle;
  String get deletionCodeAbout;
  String get deleteOnlineData;
  String get deleteOnlineDataQuestion;
  String deleteOnlineDataAbout({required bool openGame});
  String get playerNotOpened;

  /// [page] is the address where it can be done.
  String oldPlayerDeleted(String page);
  String get startWithNewPlayer;
  String get wentWrongHere;
  String onlineError(OnlineError error);

  // ---- friend games: the invite ----

  String get change;
  String get openGameTitle;

  /// Goes on with the open game.
  String get continueGame;
  String get inviteFriendTitle;
  String get sendInviteLink;
  String get howInvitesWork;
  String get invitedTitle;
  String get tapLinkInMessage;
  String get haveCode;
  String get inviteCode;
  String get join;
  String get codeNotComplete;
  String inviteByLink(Uri link);
  String inviteByCode(String code);
  String get waitingForFriend;
  String get howToSendLink;
  String get sendLink;
  String get copyLink;
  String get copied;
  String linkFails(String code);

  /// The same for a screen reader, with [code] letter by letter.
  String linkFailsSpoken(String code);
  String get cancelInvite;

  String get friendsInvite;
  String wantsToPlay(String? friend);
  String youPlay(Side side);
  String clockEach({required int minutes, required int seconds});
  String get ownInviteCancelled;
  String get play;
  String get friendInOtherGame;
  String get inviteGoneOtherGame;
  String get goToOtherGame;
  String get alreadyPlayed;

  // ---- friend games: the game ----

  String get connecting;
  String get noAnswerYet;
  String get noConnectionTrying;
  String get reconnecting;
  String get playHere;
  String get almostReady;
  String friendNotHere(String? friend);
  String get writeToFriend;
  String get leaveGame;
  String get notConnected;
  String waitingFor(String? friend, {required Side you});
  String offersDraw(String? friend);
  String get drawOffered;
  String friendAway(String? friend, {required int seconds});

  /// Said once, without a countdown.
  String friendAwaySpoken(String? friend);
  String friendStillAway(String? friend);
  String wantsRematch(String? friend);
  String get rematch;
  String get rematchAsked;
  String get accept;
  String get acceptRematch;
  String get acceptDraw;
  String get decline;
  String get declineDraw;
  String get claimWin;
  String get claimWinSpoken;
  String get no;
}
