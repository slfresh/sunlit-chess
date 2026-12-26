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

/// German. The player is "du".
class TextsDe implements Texts {
  const TextsDe();

  // ---- a friend without a name, at the start of a sentence and inside it ----

  static String _friend(String? name) => name ?? 'Dein Freund';
  static String _friendAccusative(String? name) => name ?? 'deinen Freund';

  // ---- the pieces, each form written out ----

  static const _piece = {
    Role.pawn: 'Bauer',
    Role.knight: 'Springer',
    Role.bishop: 'Läufer',
    Role.rook: 'Turm',
    Role.queen: 'Dame',
    Role.king: 'König',
  };
  static const _thePiece = {
    Role.pawn: 'der Bauer',
    Role.knight: 'der Springer',
    Role.bishop: 'der Läufer',
    Role.rook: 'der Turm',
    Role.queen: 'die Dame',
    Role.king: 'der König',
  };

  /// At the start of a sentence, also after a colon.
  static const _thePieceFirst = {
    Role.pawn: 'Der Bauer',
    Role.knight: 'Der Springer',
    Role.bishop: 'Der Läufer',
    Role.rook: 'Der Turm',
    Role.queen: 'Die Dame',
    Role.king: 'Der König',
  };
  static const _thePieceAccusative = {
    Role.pawn: 'den Bauern',
    Role.knight: 'den Springer',
    Role.bishop: 'den Läufer',
    Role.rook: 'den Turm',
    Role.queen: 'die Dame',
    Role.king: 'den König',
  };
  static const _thePieceDative = {
    Role.pawn: 'dem Bauern',
    Role.knight: 'dem Springer',
    Role.bishop: 'dem Läufer',
    Role.rook: 'dem Turm',
    Role.queen: 'der Dame',
    Role.king: 'dem König',
  };
  static const _aPieceAccusative = {
    Role.pawn: 'einen Bauern',
    Role.knight: 'einen Springer',
    Role.bishop: 'einen Läufer',
    Role.rook: 'einen Turm',
    Role.queen: 'eine Dame',
    Role.king: 'einen König',
  };
  static const _yourPieceAccusative = {
    Role.pawn: 'deinen Bauern',
    Role.knight: 'deinen Springer',
    Role.bishop: 'deinen Läufer',
    Role.rook: 'deinen Turm',
    Role.queen: 'deine Dame',
    Role.king: 'deinen König',
  };
  static const _thisPiece = {
    Role.pawn: 'Dieser Bauer',
    Role.knight: 'Dieser Springer',
    Role.bishop: 'Dieser Läufer',
    Role.rook: 'Dieser Turm',
    Role.queen: 'Diese Dame',
    Role.king: 'Dieser König',
  };
  static const _becomes = {
    Role.pawn: 'wird zum Bauern',
    Role.knight: 'wird zum Springer',
    Role.bishop: 'wird zum Läufer',
    Role.rook: 'wird zum Turm',
    Role.queen: 'wird zur Dame',
    Role.king: 'wird zum König',
  };
  static const _whitePiece = {
    Role.pawn: 'weißer Bauer',
    Role.knight: 'weißer Springer',
    Role.bishop: 'weißer Läufer',
    Role.rook: 'weißer Turm',
    Role.queen: 'weiße Dame',
    Role.king: 'weißer König',
  };
  static const _blackPiece = {
    Role.pawn: 'schwarzer Bauer',
    Role.knight: 'schwarzer Springer',
    Role.bishop: 'schwarzer Läufer',
    Role.rook: 'schwarzer Turm',
    Role.queen: 'schwarze Dame',
    Role.king: 'schwarzer König',
  };
  static const _whitePieceFirst = {
    Role.pawn: 'Weißer Bauer',
    Role.knight: 'Weißer Springer',
    Role.bishop: 'Weißer Läufer',
    Role.rook: 'Weißer Turm',
    Role.queen: 'Weiße Dame',
    Role.king: 'Weißer König',
  };
  static const _blackPieceFirst = {
    Role.pawn: 'Schwarzer Bauer',
    Role.knight: 'Schwarzer Springer',
    Role.bishop: 'Schwarzer Läufer',
    Role.rook: 'Schwarzer Turm',
    Role.queen: 'Schwarze Dame',
    Role.king: 'Schwarzer König',
  };

  // ---- the boards, for screen readers ----

  @override
  String pieceName(Piece piece) => (piece.color == Side.white ? _whitePieceFirst : _blackPieceFirst)[piece.role]!;

  @override
  String squareName(Square square, Piece? piece) => piece == null
      ? '${square.name}, leer'
      : '${square.name}, ${(piece.color == Side.white ? _whitePiece : _blackPiece)[piece.role]!}';

  @override
  String? squareHint({required bool target, required bool check, Suggested? suggested}) {
    final all = [
      if (target) 'Hierher ziehen' else if (check) 'Im Schach',
      if (suggested == Suggested.piece)
        'Vorgeschlagene Figur'
      else if (suggested == Suggested.square)
        'Vorgeschlagenes Feld',
    ];
    return all.isEmpty ? null : all.join(', ');
  }

  // ---- the sentences of the review ----

  @override
  String get thatIsCheckmate => 'Das ist Schachmatt.';
  @override
  String get onlyLegalMove => 'Das war der einzige erlaubte Zug.';
  @override
  String get knownOpeningMove => 'Das ist ein bekannter Eröffnungszug.';
  @override
  String get bestMoveHere => 'Das ist hier der beste Zug.';
  @override
  String get asGoodAsBest => 'Das ist fast genauso gut wie der beste Zug.';
  @override
  String goodMove({String? better}) =>
      better == null ? 'Das ist ein guter Zug.' : 'Das ist ein guter Zug. Etwas besser war noch $better.';

  @override
  String badMove(MoveLabel label, {String? better}) {
    final verdict = switch (label) {
      MoveLabel.blunder => 'Das ist ein schwerer Fehler.',
      MoveLabel.mistake => 'Das ist ein Fehler.',
      _ => 'Das ist etwas ungenau.',
    };
    if (better == null) return verdict;
    return label == MoveLabel.blunder ? '$verdict Viel besser war $better.' : '$verdict Besser war $better.';
  }

  @override
  String get endsInStalemate => 'Das ist Patt, also endet die Partie remis.';
  @override
  String get nobodyCanWin => 'Jetzt hat keine Seite mehr genug Figuren, um zu gewinnen.';
  @override
  String letsMate(Side side, int moves) => moves == 1
      ? 'Danach kann ${sideName(side)} im nächsten Zug matt setzen.'
      : 'Danach kann ${sideName(side)} das Matt in $moves Zügen erzwingen.';
  @override
  String wasCheckmate(String move) => '$move wäre Matt gewesen.';

  @override
  String couldHaveMated(Side side, int moves, {String? first}) {
    final what = moves == 1 ? 'in einem Zug matt setzen' : 'das Matt in $moves Zügen erzwingen';
    return first == null ? '${sideName(side)} hätte $what können.' : 'Mit $first hätte ${sideName(side)} $what können.';
  }

  static String _prize(Prize prize) => switch (prize) {
    PieceWon(:final role, :final square, :final paid) => [
      if (square != null)
        '${_thePieceAccusative[role]!} auf ${square.name}'
      else if (role == Role.queen)
        _thePieceAccusative[role]!
      else
        _aPieceAccusative[role]!,
      if (paid != null) 'für ${_aPieceAccusative[paid]!}',
      'gewinnen',
    ].join(' '),
    PawnPromoted() => 'einen Bauern umwandeln',
    MaterialWon() => 'Material gewinnen',
  };

  @override
  String letsWin(Side side, Prize prize) => 'Danach kann ${sideName(side)} ${_prize(prize)}.';

  @override
  String couldHaveWon(Side side, Prize prize, {required String best, required bool takes}) => takes
      ? 'Mit $best hätte ${sideName(side)} ${_prize(prize)} können.'
      : 'Nach $best hätte ${sideName(side)} ${_prize(prize)} können.';

  // ---- the language ----

  @override
  String get languageCode => 'de';
  @override
  String get languageName => 'Deutsch';
  @override
  Map<Role, String> get pieceLetters => const {
    Role.king: 'K',
    Role.queen: 'D',
    Role.rook: 'T',
    Role.bishop: 'L',
    Role.knight: 'S',
  };

  // ---- on several pages ----

  @override
  String sideName(Side side) => side == Side.white ? 'Weiß' : 'Schwarz';
  @override
  String get randomSide => 'Zufall';
  @override
  String get you => 'Du';
  @override
  String get yourFriend => _friend(null);
  @override
  String get noClock => 'Ohne Uhr';
  @override
  String clock({required int minutes, required int seconds}) =>
      seconds == 0 ? '$minutes Min.' : '$minutes Min. + $seconds Sek.';
  @override
  String get settings => 'Einstellungen';
  @override
  String get tryAgain => 'Nochmal versuchen';
  @override
  String get back => 'Zurück';
  @override
  String get keepIt => 'Behalten';
  @override
  String get delete => 'Löschen';
  @override
  String get hint => 'Tipp';
  @override
  String get review => 'Analyse';
  @override
  String get howToPlay => 'So wird gespielt';
  @override
  String get puzzles => 'Aufgaben';
  @override
  String get pastGames => 'Frühere Partien';
  @override
  String get privacyPolicy => 'Datenschutzerklärung';

  // ---- opponents ----

  @override
  String levelName(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Anfänger',
    OpponentLevel.casual => 'Hobby',
    OpponentLevel.club => 'Verein',
    OpponentLevel.strongClub => 'Starker Verein',
    OpponentLevel.expert => 'Experte',
    OpponentLevel.maximum => 'Maximum',
  };
  @override
  String levelAbout(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Lernt noch. Lässt oft Figuren ungedeckt stehen.',
    OpponentLevel.casual => 'Spielt zum Spaß. Sieht einfache Drohungen und übersieht den Rest.',
    OpponentLevel.club => 'Spielt wie ein Mensch im Schachverein.',
    OpponentLevel.strongClub => 'Spielt wie ein guter Vereinsspieler und verschenkt selten etwas.',
    OpponentLevel.expert => 'Bestraft die meisten Fehler.',
    OpponentLevel.maximum => 'Volle Stärke. Rechne damit, dass du verlierst.',
  };

  // ---- links that open the app ----

  @override
  String get linkNotComplete =>
      'Dieser Einladungslink ist nicht vollständig. Lass ihn dir von deinem Freund noch einmal schicken.';
  @override
  String get finishGameFirst => 'Spiele erst diese Partie zu Ende und tippe dann noch einmal auf den Link.';

  // ---- home ----

  @override
  String get newToChess => 'Neu im Schach? Lerne es hier';
  @override
  String continueAgainst(String opponent) => 'Weiter gegen $opponent';
  @override
  String get playComputer => 'Gegen den Computer';
  @override
  String get playFriend => 'Gegen Freunde';

  // ---- new game ----

  @override
  String get newGame => 'Neue Partie';
  @override
  String get startNewGameQuestion => 'Neue Partie beginnen?';
  @override
  String unfinishedWillBeDeleted(String opponent) => 'Deine offene Partie gegen $opponent wird dann gelöscht.';
  @override
  String get startNew => 'Neu beginnen';
  @override
  String playAgainst(String opponent) => 'Gegen $opponent spielen';
  @override
  String get opponentTitle => 'Gegner';
  @override
  String get youPlayTitle => 'Du spielst';
  @override
  String get clockTitle => 'Uhr';

  // ---- every game ----

  @override
  String get more => 'Mehr';
  @override
  String get board3D => '3D-Brett';
  @override
  String get board2D => '2D-Brett';
  @override
  String get openingBoard => 'Das Brett wird aufgebaut';
  @override
  String yourTime(String time) => 'Deine Zeit: $time';
  @override
  String opponentTime(String? opponent, String time) => 'Zeit von ${opponent ?? 'deinem Freund'}: $time';
  @override
  String youMoved(MoveParts move) => 'Du: ${spokenMove(move)}.';
  @override
  String opponentMoved(String? opponent, MoveParts move) => '${_friend(opponent)}: ${spokenMove(move)}.';
  @override
  String sideMoved(Side side, MoveParts move) => '${sideName(side)}: ${spokenMove(move)}.';

  @override
  String spokenMove(MoveParts move) {
    final end = move.mate ? ', schachmatt' : (move.check ? ', Schach' : '');
    if (move.castling case final side?) return '${side == CastlingSide.king ? 'kurze' : 'lange'} Rochade$end';
    return [
          _piece[move.role]!,
          if (move.from.isNotEmpty) move.from,
          move.takes ? 'schlägt auf' : 'nach',
          move.to!.name,
        ].join(' ') +
        (move.promotion == null ? '' : ', ${_becomes[move.promotion]!}') +
        end;
  }

  @override
  String yourMove(Side you, {required bool check}) =>
      check ? '${sideName(you)}, du stehst im Schach' : '${sideName(you)}, du bist am Zug';
  @override
  String get lookingBack => 'Frühere Stellung. Zurück: aufs Brett tippen';
  @override
  String get takeBack => 'Zug zurücknehmen';
  @override
  String get offerDraw => 'Remis anbieten';
  @override
  String get claimDraw => 'Remis beanspruchen';
  @override
  String get resign => 'Aufgeben';
  @override
  String get resignQuestion => 'Diese Partie aufgeben?';
  @override
  String get choosePromotion => 'Wähle eine Figur für deinen Bauern';
  @override
  String promoteTo(Role role) => 'Umwandeln in ${_aPieceAccusative[role]!}';

  @override
  String resultTitle({required bool? won, required String? opponent}) => switch (won) {
    null => 'Remis',
    true => 'Du hast gewonnen',
    false => '${_friend(opponent)} hat gewonnen',
  };
  @override
  String resultWhy(GameEnd end, {required bool won, required String? opponent}) => switch (end) {
    GameEnd.checkmate => 'Schachmatt',
    GameEnd.stalemate => 'Patt: kein erlaubter Zug, aber kein Schach',
    GameEnd.resignation => won ? '${_friend(opponent)} hat aufgegeben' : 'Du hast aufgegeben',
    GameEnd.timeout => won ? 'Die Zeit von ${opponent ?? 'deinem Freund'} ist abgelaufen' : 'Deine Zeit ist abgelaufen',
    GameEnd.timeoutDraw => 'Die Zeit ist abgelaufen, aber zum Gewinnen waren zu wenige Figuren übrig',
    GameEnd.agreement => 'Beide waren einverstanden',
    GameEnd.threefold || GameEnd.fivefold => 'Dieselbe Stellung kam immer wieder vor',
    GameEnd.fiftyMoves => 'Fünfzig Züge ohne Schlagen und ohne Bauernzug',
    GameEnd.seventyFiveMoves => 'Fünfundsiebzig Züge ohne Schlagen und ohne Bauernzug',
    GameEnd.insufficientMaterial => 'Zum Gewinnen sind zu wenige Figuren übrig',
    GameEnd.abandoned => won ? '${_friend(opponent)} hat die Partie verlassen' : 'Die Partie wurde abgebrochen',
  };

  @override
  String refusal(Refusal r) {
    String by() => '${_thePieceFirst[r.byRole!]!} auf ${r.by!.name}';
    return switch (r.kind) {
      RefusalKind.kingsTouch => 'Auf ${r.target!.name} stünde dein König neben dem anderen. Das ist nie erlaubt.',
      RefusalKind.kingGuarded => '${by()} bewacht ${r.target!.name}.',
      RefusalKind.inCheck => 'Rette zuerst deinen König: ${by()} gibt Schach.',
      RefusalKind.doubleCheck => 'Zwei Figuren geben Schach. Nur der König kann ziehen.',
      RefusalKind.pinned => 'Diese Figur schützt deinen König vor ${_thePieceDative[r.byRole!]!} auf ${r.by!.name}.',
      RefusalKind.ownPiece => 'Dort steht schon eine eigene Figur.',
      RefusalKind.blocked => 'Die Figur auf ${r.at!.name} steht im Weg.',
      RefusalKind.pawnBlocked => 'Der Bauer ist blockiert. Geradeaus kann er nicht schlagen.',
      RefusalKind.pawnDiagonal => 'Schräg zieht ein Bauer nur, wenn er dort etwas schlägt.',
      RefusalKind.pawnTwice => 'Zwei Felder darf ein Bauer nur bei seinem ersten Zug gehen.',
      RefusalKind.enPassantLate => 'En passant geht nur sofort nach dem Doppelschritt.',
      RefusalKind.castlingGone => 'Keine Rochade: Der König oder dieser Turm hat schon einmal gezogen.',
      RefusalKind.castlingNoRook => 'Keine Rochade: In dieser Ecke steht kein Turm von dir.',
      RefusalKind.castlingBlocked => 'Noch keine Rochade: Die Figur auf ${r.at!.name} steht im Weg.',
      RefusalKind.castlingInCheck => 'Im Schach keine Rochade: ${by()} greift deinen König an.',
      RefusalKind.castlingThrough => 'Keine Rochade: ${by()} bewacht ${r.at!.name}.',
      RefusalKind.pattern => switch (r.role) {
        Role.pawn => 'Ein Bauer zieht geradeaus und schlägt schräg.',
        Role.knight => 'Ein Springer geht zwei Felder geradeaus und eins zur Seite.',
        Role.bishop => 'Ein Läufer zieht nur schräg.',
        Role.rook => 'Ein Turm zieht nur gerade.',
        Role.queen => 'Eine Dame zieht gerade oder schräg.',
        Role.king => 'Ein König geht immer nur ein Feld weit.',
      },
      RefusalKind.stuck when r.role == Role.king => 'Der König hat gerade kein sicheres Feld.',
      RefusalKind.stuck => '${_thisPiece[r.role]!} kann gerade nicht ziehen.',
    };
  }

  // ---- a game against the computer ----

  @override
  String computerAt(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Computer, Stufe Anfänger',
    OpponentLevel.casual => 'Computer, Stufe Hobby',
    OpponentLevel.club => 'Computer, Stufe Verein',
    OpponentLevel.strongClub => 'Computer, Stufe Starker Verein',
    OpponentLevel.expert => 'Computer, Stufe Experte',
    OpponentLevel.maximum => 'Computer, Stufe Maximum',
  };
  @override
  String thinking(String opponent) => '$opponent denkt nach';
  @override
  String wantsToPlayOn(String opponent) => '$opponent möchte weiterspielen.';
  @override
  String stoppedThinking(String opponent) => '$opponent denkt nicht mehr nach.';
  @override
  String foundNoMove(String opponent) => '$opponent hat keinen Zug gefunden.';
  @override
  String opponentWillWin(String opponent) => 'Dann gewinnt $opponent.';
  @override
  String get keepPlaying => 'Weiterspielen';
  @override
  String get noHint => 'Gerade gibt es keinen Tipp.';
  @override
  String hintFrom(Role piece, Square from) => 'Tipp: Schau dir ${_yourPieceAccusative[piece]!} auf ${from.name} an';
  @override
  String hintTo(Role piece, Square from, Square to) => 'Tipp: ${_piece[piece]!} von ${from.name} nach ${to.name}';

  // ---- past games ----

  @override
  String get noPastGames => 'Hier erscheinen deine beendeten Partien. Du kannst sie dann analysieren.';
  @override
  String get deleteGame => 'Diese Partie löschen';
  @override
  String get deleteGameQuestion => 'Diese Partie löschen?';
  @override
  String get cannotBeBroughtBack => 'Sie lässt sich nicht wiederherstellen.';
  @override
  String get showOlderGames => 'Ältere Partien zeigen';
  @override
  String pastGameTitle({required bool? won, required String? opponent}) {
    final name = _friendAccusative(opponent);
    return switch (won) {
      null => 'Remis gegen $name',
      true => 'Gewonnen gegen $name',
      false => 'Verloren gegen $name',
    };
  }

  @override
  String pastGameAbout({required String date, required Side you, required int moves}) =>
      '$date, ${sideName(you)}, ${moves == 1 ? '1 Zug' : '$moves Züge'}';

  // ---- review ----

  @override
  String reviewAgainst(String? opponent) => 'Analyse: Partie gegen ${_friendAccusative(opponent)}';
  @override
  String get goingThroughGame => 'Deine Partie wird analysiert';
  @override
  String get reviewProgress => 'Fortschritt der Analyse';
  @override
  String get reviewStopped => 'Die Analyse wurde unterbrochen. Versuche es noch einmal.';
  @override
  String get startOfGame => 'Der Anfang der Partie';
  @override
  String moveLabel(MoveLabel label) => switch (label) {
    MoveLabel.best => 'Bester Zug',
    MoveLabel.good => 'Guter Zug',
    MoveLabel.inaccuracy => 'Ungenauigkeit',
    MoveLabel.mistake => 'Fehler',
    MoveLabel.blunder => 'Patzer',
    MoveLabel.forced => 'Einziger Zug',
    MoveLabel.book => 'Eröffnung',
  };
  @override
  String get checkingMove => 'Dein Zug wird geprüft';
  @override
  String findBetterMove(Side side) => 'Finde einen besseren Zug für ${sideName(side)}.';
  @override
  String get thatIsBest => 'Ja, das ist der beste Zug.';
  @override
  String get worksAsWell => 'Guter Zug. Das geht auch.';
  @override
  String get somethingBetter => 'Es gibt etwas Besseres. Versuche einen anderen Zug.';
  @override
  String get moveNotChecked => 'Der Zug konnte nicht geprüft werden. Versuche es noch einmal.';
  @override
  String get showBetterMove => 'Besserer Zug';
  @override
  String get hideBetterMove => 'Zug ausblenden';
  @override
  String get stopTrying => 'Abbrechen';
  @override
  String get tryMoveAgain => 'Neu versuchen';
  @override
  String get accuracy => 'Genauigkeit';
  @override
  String opponentColumn(String? opponent) => _friend(opponent);
  @override
  String get inaccuracies => 'Ungenauigkeiten';
  @override
  String get mistakes => 'Fehler';
  @override
  String get blunders => 'Patzer';
  @override
  String percent(int n) => '$n\u00a0%';
  @override
  String spokenPercent(int n) => '$n Prozent';
  @override
  String whitesChance(int percent) => 'Gewinnchance für Weiß: ${this.percent(percent)}';
  @override
  String get whitesChanceByMove => 'Gewinnchance für Weiß, Zug für Zug';
  @override
  String get firstPosition => 'Erste Stellung';
  @override
  String get previousMove => 'Voriger Zug';
  @override
  String get nextMove => 'Nächster Zug';
  @override
  String get lastPosition => 'Letzte Stellung';

  // ---- puzzles ----

  @override
  String get kindOfPuzzle => 'Art der Aufgabe';
  @override
  String puzzleTheme(PuzzleTheme theme) => switch (theme) {
    PuzzleTheme.any => 'Alle',
    PuzzleTheme.mate => 'Schachmatt',
    PuzzleTheme.fork => 'Gabel',
    PuzzleTheme.pin => 'Fesselung und Spieß',
    PuzzleTheme.discovered => 'Abzugsangriff',
    PuzzleTheme.sacrifice => 'Opfer',
    PuzzleTheme.defence => 'Verteidigung',
    PuzzleTheme.endgame => 'Endspiel',
  };
  @override
  String get watchMove => 'Achte auf den Zug';
  @override
  String findBestMove(Side side) => 'Finde den besten Zug für ${sideName(side)}';
  @override
  String get goodKeepGoing => 'Gut. Mach weiter';
  @override
  String get notThatOne => 'Leider nicht. Versuche es noch einmal';
  @override
  String get solved => 'Gelöst';
  @override
  String get thisIsSolution => 'Das ist die Lösung';
  @override
  String get thatWasSolution => 'Das war die Lösung';
  @override
  String get allPuzzlesDone => 'Du hast alle Aufgaben dieser Art gelöst';
  @override
  String get puzzleNotOpened => 'Die Aufgabe konnte nicht geöffnet werden';
  @override
  String puzzleRating(int rating, {int? change}) {
    final by = change == null || change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change)';
    return 'Deine Aufgabenwertung: $rating$by';
  }

  @override
  String get nextPuzzle => 'Nächste Aufgabe';
  @override
  String get startOver => 'Von vorn beginnen';
  @override
  String get solution => 'Lösung';

  // ---- settings ----

  @override
  String get languageTitle => 'Sprache';
  @override
  String get automaticLanguage => 'Automatisch';
  @override
  String get lookTitle => 'Aussehen';
  @override
  String look(Look look) => switch (look) {
    Look.window => 'Fensterlicht',
    Look.porcelain => 'Porzellan und Tinte',
    Look.quarry => 'Steinbruch',
  };
  @override
  String get boardTitle => 'Brett';
  @override
  String get detailTitle => '3D-Details';
  @override
  String get detailAuto => 'Automatisch';
  @override
  String get detailHigh => 'Hoch';
  @override
  String get detailMedium => 'Mittel';
  @override
  String get detailLow => 'Niedrig';
  @override
  String get playingTitle => 'Beim Spielen';
  @override
  String get showTargets => 'Zeigen, wohin eine Figur ziehen kann';
  @override
  String get showCoordinates => 'Buchstaben und Zahlen am 2D-Brett';
  @override
  String get alwaysQueen => 'In Partien immer in eine Dame umwandeln';
  @override
  String get soundTitle => 'Ton und Vibration';
  @override
  String get sound => 'Ton';
  @override
  String get vibration => 'Vibration';

  // ---- the chess school ----

  @override
  String get learn => 'Lernen';
  @override
  String get schoolTitle => 'Schachschule';
  @override
  String get schoolNotOpened => 'Die Lektionen konnten nicht geöffnet werden.';
  @override
  String get startHere => 'Fang hier an';
  @override
  String get goOnHere => 'Deine nächste Lektion';
  @override
  String get allLessonsDone => 'Du hast alle Lektionen geschafft. Du kannst jede wiederholen, wann immer du magst.';
  @override
  String lessonsDone(int done, int all) => '$done von $all';
  @override
  String stars(int n) => '$n von 3 Sternen';
  @override
  String lessonStep(int step, int all) => 'Schritt $step von $all';
  @override
  String get previousStep => 'Einen Schritt zurück';
  @override
  String get lessonWrong => 'Leider nicht. Versuche es noch einmal.';
  @override
  String get lessonRight => 'Richtig!';
  @override
  String get chooseShown => 'Wähle einen der Züge mit Pfeil.';
  @override
  String wouldBeTaken(Square square, Role by) => 'Vorsicht: Auf ${square.name} würde dich ${_thePiece[by]!} schlagen.';
  @override
  String get shownByArrow => 'Der Pfeil zeigt den Zug. Spiele ihn.';
  @override
  String collected({required int moves, required int fewest}) {
    final done = moves == 1 ? '1 Zug.' : '$moves Züge.';
    return moves == fewest ? '$done Schneller geht es nicht!' : '$done Es geht auch mit $fewest.';
  }

  @override
  String get startAgain => 'Von vorn';
  @override
  String get lessonDone => 'Lektion geschafft!';
  @override
  String get lessonAgain => 'Noch einmal';
  @override
  String get nextLesson => 'Nächste Lektion';
  @override
  String get backToSchool => 'Alle Lektionen';
  @override
  String get practise => 'Mit Aufgaben üben';

  // ---- how to play ----

  @override
  String howToTitle(HowTo part) => switch (part) {
    HowTo.aim => 'Das Ziel',
    HowTo.pawn => 'Bauer',
    HowTo.knight => 'Springer',
    HowTo.bishop => 'Läufer',
    HowTo.rook => 'Turm',
    HowTo.queen => 'Dame',
    HowTo.king => 'König',
    HowTo.castling => 'Rochade',
    HowTo.enPassant => 'En passant',
    HowTo.draws => 'Remis',
  };
  @override
  String howToText(HowTo part) => switch (part) {
    HowTo.aim =>
      'Greife den König so an, dass er nicht mehr entkommen kann. Das ist Schachmatt, und die Partie ist zu Ende. '
          'Hier greift der Turm auf der obersten Reihe an, und jeder Ausweg ist versperrt.',
    HowTo.pawn =>
      'Er zieht ein Feld vorwärts, von seinem Startfeld aus auch zwei. Schlagen kann er nur schräg. '
          'Auf der letzten Reihe wird er zu einer Figur deiner Wahl, meistens zu einer Dame.',
    HowTo.knight =>
      'Er springt in L-Form: zwei Felder in eine Richtung und eins zur Seite. '
          'Nur er kann über andere Figuren springen.',
    HowTo.bishop => 'Er zieht schräg, so weit er will.',
    HowTo.rook => 'Er zieht gerade, so weit er will.',
    HowTo.queen => 'Sie zieht wie Turm und Läufer zusammen. Sie ist deine stärkste Figur.',
    HowTo.king => 'Er geht ein Feld weit in jede Richtung, aber nie auf ein angegriffenes Feld. Pass gut auf ihn auf.',
    HowTo.castling =>
      'Einmal in der Partie darf der König zwei Felder in Richtung eines Turms ziehen, und der Turm springt auf seine '
          'andere Seite. Beide dürfen vorher nicht gezogen haben, und zwischen ihnen darf nichts stehen. '
          'Der König darf nicht im Schach stehen, über kein angegriffenes Feld gehen und auf keinem landen.',
    HowTo.enPassant =>
      'Geht ein Bauer zwei Felder vor und landet neben deinem Bauern, darfst du ihn schlagen, '
          'als wäre er nur ein Feld gegangen. Das geht nur sofort, mit dem nächsten Zug.',
    HowTo.draws =>
      'Niemand gewinnt, wenn ein Spieler keinen erlaubten Zug hat und nicht im Schach steht (Patt, hier im Bild), '
          'wenn zu wenige Figuren übrig sind, wenn dieselbe Stellung dreimal vorkommt oder nach fünfzig Zügen '
          'ohne Schlagen und ohne Bauernzug.',
  };

  // ---- about ----

  @override
  String get about => 'Über die App';
  @override
  String get aboutLicence =>
      '$appName ist frei und quelloffen, unter der GNU General Public License, Version 3. '
      'Du darfst den Code nutzen, studieren, weitergeben und verändern. Es gibt keinerlei Garantie. '
      'Der Name, das Logo und die Bilder gehören nicht zu dieser Lizenz. '
      'Die Bilder darfst du unverändert zusammen mit der App weitergeben.';
  @override
  String get sourceCode => 'Quellcode';
  @override
  String get enginesTitle => 'Schachprogramme';
  @override
  String get aboutEngines =>
      'Stockfish und Fairy-Stockfish, von den Stockfish-Entwicklern und Fabian Fichter (GPL 3).\n'
      'Leela Chess Zero, von den LCZero-Autoren (GPL 3).\n'
      'Maia, ein neuronales Netz, das wie ein Mensch spielt, vom Projekt Maia Chess (GPL 3).';
  @override
  String get rulesTitle => 'Regeln und Formeln';
  @override
  String get aboutRules =>
      'Die Schachregeln stammen von dartchess, aus dem Lichess-Projekt (GPL 3). '
      'Die Genauigkeit in der Analyse wird nach der Methode berechnet, die Lichess veröffentlicht hat.';
  @override
  String get aboutPuzzles => 'Ausgewählt aus der freien Aufgabensammlung von lichess.org (CC0).';
  @override
  String get privacyTitle => 'Datenschutz';
  @override
  String get aboutPrivacy =>
      'Partien gegen den Computer, Aufgaben, Lektionen, Analysen und Einstellungen bleiben auf diesem Handy. '
      'Partien mit Freunden laufen über unseren Server in Deutschland. Er speichert den Namen und das Bild, '
      'die du gewählt hast, eine zufällige Spielernummer und die Züge. '
      'Beendete Partien mit Freunden werden dort nach 30 Tagen gelöscht. '
      'Wenn dein Handy Sicherungen macht, enthalten sie deine Partien, Analysen und deinen Stand bei Aufgaben und Lektionen.';
  @override
  String get allLicences => 'Alle Lizenzen';

  // ---- friend games: the player ----

  @override
  String get chooseYourPlayer => 'Wähle deinen Spieler';
  @override
  String get yourPlayer => 'Dein Spieler';
  @override
  String get howFriendSeesYou => 'So sieht dich dein Freund. Du musst dich nicht anmelden.';
  @override
  String get howFriendSeesYouInvited =>
      'Ein Freund lädt dich zu einer Partie ein. Wähle zuerst, wie er dich sieht. Du musst dich nicht anmelden.';
  @override
  String get playerGone => 'Deinen Online-Spieler gibt es nicht mehr. Hier kannst du einen neuen anlegen.';
  @override
  String get nameTitle => 'Name';
  @override
  String get otherNames => 'Andere Namen';
  @override
  String get pictureTitle => 'Bild';
  @override
  String avatar(String name) => switch (name) {
    'fox' => 'Fuchs',
    'owl' => 'Eule',
    'otter' => 'Otter',
    'bear' => 'Bär',
    'hare' => 'Hase',
    'wolf' => 'Wolf',
    'heron' => 'Reiher',
    'badger' => 'Dachs',
    'lynx' => 'Luchs',
    'seal' => 'Robbe',
    'crane' => 'Kranich',
    'stag' => 'Hirsch',
    'turtle' => 'Schildkröte',
    'raven' => 'Rabe',
    'moth' => 'Nachtfalter',
    'koi' => 'Koi',
    _ => name,
  };
  @override
  String get save => 'Speichern';
  @override
  String get next => 'Weiter';
  @override
  String get serverKeeps =>
      'Dein Spieler und deine Partien mit Freunden liegen auf unserem Server in Deutschland. Dein Freund sieht auch, '
      'ob du verbunden bist. Ein Spieler, der 12 Monate nicht benutzt wird, wird gelöscht.';
  @override
  String get yourDataTitle => 'Deine Daten';
  @override
  String get deletionCodeAbout =>
      'Mit diesem Code kannst du deine Online-Daten über das Internet löschen, auch ohne dieses Handy. '
      'Bewahre ihn gut auf und gib ihn nicht weiter.';
  @override
  String get deleteOnlineData => 'Meine Online-Daten löschen';
  @override
  String get deleteOnlineDataQuestion => 'Deine Online-Daten löschen?';
  @override
  String deleteOnlineDataAbout({required bool openGame}) =>
      'Dein Online-Spieler wird vom Server gelöscht, und dein Name und dein Bild verschwinden dort aus den Partien mit '
      'deinen Freunden. Dein Freund kann die Züge noch bis zu 30 Tage sehen und behält beendete Partien auf dem '
      'eigenen Handy. Die Partien auf diesem Handy bleiben. '
      '${!openGame ? '' : 'Eine Partie mit einem Freund, die noch läuft, geht verloren. Öffne zuerst deine letzte Partie, wenn du sie behalten willst. '}'
      'Das lässt sich nicht rückgängig machen.';
  @override
  String get playerNotOpened =>
      'Dein gespeicherter Spieler konnte auf diesem Handy nicht geöffnet werden. '
      'Wenn das immer wieder passiert, fang mit einem neuen an. Die Partien auf diesem Handy bleiben.';
  @override
  String oldPlayerDeleted(String page) =>
      'Der alte Spieler auf dem Server wird nach 12 Monaten ohne Partien mit Freunden von selbst gelöscht. '
      'Mit seinem Löschcode kannst du ihn schon jetzt auf der Webseite $page löschen.';
  @override
  String get startWithNewPlayer => 'Mit neuem Spieler anfangen';
  @override
  String get wentWrongHere => 'Auf diesem Handy ist etwas schiefgegangen. Bitte versuche es noch einmal.';

  @override
  String onlineError(OnlineError error) => switch (error) {
    OnlineError.badRequest || OnlineError.tooLarge =>
      'An dieser Anfrage stimmt etwas nicht. Bitte aktualisiere die App und versuche es noch einmal.',
    OnlineError.unauthorized => 'Deinen Online-Spieler gibt es nicht mehr. Du kannst jederzeit einen neuen anlegen.',
    OnlineError.notFound => 'Diese Partie oder Einladung gibt es nicht mehr. Einladungen gelten 24 Stunden.',
    OnlineError.ownInvite => 'Das ist deine eigene Einladung. Schick sie einem Freund, um zu spielen.',
    OnlineError.inviteUsed => 'Diese Einladung hat schon jemand angenommen. Bitte deinen Freund um eine neue.',
    OnlineError.alreadyStarted => 'Die Partie hat schon begonnen. Du kannst sie nur noch aufgeben.',
    OnlineError.rateLimited => 'Das war viel auf einmal. Bitte warte eine Minute.',
    OnlineError.unavailable => 'Der Spielserver antwortet nicht. Bitte versuche es gleich noch einmal.',
    OnlineError.offline => 'Gerade gibt es keine Verbindung.',
    OnlineError.replaced => 'Diese Partie ist auf einem anderen Bildschirm geöffnet.',
    OnlineError.closed => 'Die Partie wurde geschlossen.',
    OnlineError.gameOver => 'Die Partie ist schon zu Ende.',
    OnlineError.notStarted => 'Die Partie hat noch nicht begonnen.',
    OnlineError.stale => 'Die Partie ist schon weiter.',
    OnlineError.outOfOrder => 'So weit ist die Partie noch nicht.',
    OnlineError.notYourTurn => 'Dein Freund ist am Zug.',
    OnlineError.illegalMove => 'Dieser Zug ist hier nicht erlaubt.',
    OnlineError.noOffer => 'Es gibt kein Angebot mehr, auf das du antworten kannst.',
    OnlineError.offerTooSoon => 'Nach deinem nächsten Zug kannst du wieder Remis anbieten.',
    OnlineError.noClaim => 'Das kannst du gerade nicht beanspruchen.',
    OnlineError.notFinished => 'Die Partie läuft noch.',
    OnlineError.opponentGone => 'Dein Freund spielt nicht mehr online.',
  };

  // ---- friend games: the invite ----

  @override
  String get change => 'Ändern';
  @override
  String get openGameTitle => 'Deine offene Partie';
  @override
  String get continueGame => 'Weiterspielen';
  @override
  String get inviteFriendTitle => 'Lade einen Freund ein';
  @override
  String get sendInviteLink => 'Einladungslink senden';
  @override
  String get howInvitesWork =>
      'Wähle WhatsApp oder eine andere App und komm dann hierher zurück. '
      'Die Partie beginnt, wenn ihr beide in der App seid.';
  @override
  String get invitedTitle => 'Hat dich ein Freund eingeladen?';
  @override
  String get tapLinkInMessage => 'Tippe auf den Link in seiner Nachricht.';
  @override
  String get haveCode => 'Ich habe einen Code';
  @override
  String get inviteCode => 'Einladungscode';
  @override
  String get join => 'Mitspielen';
  @override
  String get codeNotComplete => 'Ein Einladungscode hat 8 Buchstaben und Zahlen.';
  @override
  String inviteByLink(Uri link) => 'Spiel mit mir Schach in $appName. Tippe auf den Link, und es geht los:\n$link';
  @override
  String inviteByCode(String code) => 'Spiel mit mir Schach. Gib diesen Code in $appName ein: $code';
  @override
  String get waitingForFriend => 'Warten auf deinen Freund';
  @override
  String get howToSendLink =>
      'Schick den Link an einen Freund und komm hierher zurück. Die Partie beginnt, sobald dein Freund darauf getippt '
      'hat und ihr beide in der App seid. Der Link gilt 24 Stunden.';
  @override
  String get sendLink => 'Link senden';
  @override
  String get copyLink => 'Link kopieren';
  @override
  String get copied => 'Kopiert';
  @override
  String linkFails(String code) => 'Wenn der Link die App nicht öffnet, kann dein Freund diesen Code eingeben: $code';
  @override
  String linkFailsSpoken(String code) =>
      'Wenn der Link die App nicht öffnet, kann dein Freund diesen Code eingeben: $code';
  @override
  String get cancelInvite => 'Einladung zurückziehen';
  @override
  String get friendsInvite => 'Einladung zum Spiel';
  @override
  String wantsToPlay(String? friend) => '${_friend(friend)} möchte mit dir Schach spielen';
  @override
  String youPlay(Side side) => 'Du spielst ${sideName(side)}';
  @override
  String clockEach({required int minutes, required int seconds}) =>
      '${clock(minutes: minutes, seconds: seconds)} für jeden';
  @override
  String get ownInviteCancelled => 'Die Einladung, die du selbst verschickt hast, wird dann zurückgezogen.';
  @override
  String get play => 'Spielen';
  @override
  String get friendInOtherGame => 'In deiner anderen Partie ist schon ein Freund dabei. Spiele zuerst dort.';
  @override
  String get inviteGoneOtherGame =>
      'Diese Einladung gibt es nicht mehr. Aber du hast noch eine andere Partie mit einem Freund offen.';
  @override
  String get goToOtherGame => 'Zu meiner anderen Partie';
  @override
  String get alreadyPlayed => 'Diese Partie hast du schon gespielt.';

  // ---- friend games: the game ----

  @override
  String get connecting => 'Verbindung wird aufgebaut';
  @override
  String get noAnswerYet => 'Noch keine Antwort. Bitte prüfe deine Verbindung.';
  @override
  String get noConnectionTrying => 'Gerade keine Verbindung. Die App versucht es weiter.';
  @override
  String get reconnecting => 'Verbindung wird wiederhergestellt';
  @override
  String get playHere => 'Hier weiterspielen';
  @override
  String get almostReady => 'Gleich geht es los';
  @override
  String friendNotHere(String? friend) =>
      '${_friend(friend)} ist gerade nicht in der App. Die Partie beginnt, sobald ihr beide hier seid.';
  @override
  String get writeToFriend =>
      'Die App verschickt keine Nachrichten. Schreib deinem Freund: „Ich bin bereit, öffne $appName.“ '
      'Du kannst diese Seite verlassen und später wiederkommen.';
  @override
  String get leaveGame => 'Diese Partie verlassen';
  @override
  String get notConnected => 'Gerade nicht verbunden';
  @override
  String waitingFor(String? friend, {required Side you}) =>
      '${sideName(you)}, du wartest auf ${_friendAccusative(friend)}';
  @override
  String offersDraw(String? friend) => '${_friend(friend)} bietet Remis an';
  @override
  String get drawOffered => 'Remis angeboten';
  @override
  String friendAway(String? friend, {required int seconds}) =>
      '${_friend(friend)} ist weg. In $seconds s kannst du den Sieg fordern';
  @override
  String friendAwaySpoken(String? friend) =>
      '${_friend(friend)} ist weg. Nach einer Minute kannst du den Sieg fordern.';
  @override
  String friendStillAway(String? friend) => '${_friend(friend)} ist noch weg. Du kannst jetzt den Sieg fordern';
  @override
  String wantsRematch(String? friend) => '${_friend(friend)} möchte eine Revanche';
  @override
  String get rematch => 'Revanche';
  @override
  String get rematchAsked => 'Angefragt';
  @override
  String get accept => 'Annehmen';
  @override
  String get acceptRematch => 'Die Revanche annehmen';
  @override
  String get acceptDraw => 'Das Remis annehmen';
  @override
  String get decline => 'Ablehnen';
  @override
  String get declineDraw => 'Das Remis ablehnen';
  @override
  String get claimWin => 'Sieg fordern';
  @override
  String get claimWinSpoken => 'Den Sieg fordern';
  @override
  String get no => 'Nein';
}
