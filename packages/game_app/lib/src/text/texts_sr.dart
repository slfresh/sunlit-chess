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

/// Serbian in Cyrillic.
///
/// No sentence says whether the player or a friend is a man or a woman: the present tense, a noun or "Решено" stand
/// where a past tense would. Names stay as they are and are not bent; "играча" or "играчем" in front carries the case.
class TextsSr implements Texts {
  const TextsSr();

  static String _friend(String? name) => name ?? 'Твој пријатељ';

  /// Who or what: "топ на e8 даје шах".
  static String _piece(Role role) => switch (role) {
    Role.pawn => 'пешак',
    Role.knight => 'скакач',
    Role.bishop => 'ловац',
    Role.rook => 'топ',
    Role.queen => 'дама',
    Role.king => 'краљ',
  };

  static String _pieceFirst(Role role) => switch (role) {
    Role.pawn => 'Пешак',
    Role.knight => 'Скакач',
    Role.bishop => 'Ловац',
    Role.rook => 'Топ',
    Role.queen => 'Дама',
    Role.king => 'Краљ',
  };

  /// Whom or what: "узима топа", "претвори у даму", "за скакача".
  static String _pieceTaken(Role role) => switch (role) {
    Role.pawn => 'пешака',
    Role.knight => 'скакача',
    Role.bishop => 'ловца',
    Role.rook => 'топа',
    Role.queen => 'даму',
    Role.king => 'краља',
  };

  /// From whom or what: "штити од топа".
  static String _pieceFrom(Role role) => switch (role) {
    Role.pawn => 'пешака',
    Role.knight => 'скакача',
    Role.bishop => 'ловца',
    Role.rook => 'топа',
    Role.queen => 'даме',
    Role.king => 'краља',
  };

  static String _whitePiece(Role role) => switch (role) {
    Role.pawn => 'бели пешак',
    Role.knight => 'бели скакач',
    Role.bishop => 'бели ловац',
    Role.rook => 'бели топ',
    Role.queen => 'бела дама',
    Role.king => 'бели краљ',
  };

  static String _blackPiece(Role role) => switch (role) {
    Role.pawn => 'црни пешак',
    Role.knight => 'црни скакач',
    Role.bishop => 'црни ловац',
    Role.rook => 'црни топ',
    Role.queen => 'црна дама',
    Role.king => 'црни краљ',
  };

  static String _side(Side side) => side == Side.white ? 'бели' : 'црни';

  /// "за белог"
  static String _forSide(Side side) => side == Side.white ? 'белог' : 'црног';

  /// "Играш белим"
  static String _withSide(Side side) => side == Side.white ? 'белим' : 'црним';

  /// 1, 21, 31 and so on, but not 11.
  static bool _one(int n) => n % 10 == 1 && n % 100 != 11;

  /// "34 потеза", "21 потез"; also after "за".
  static String _moves(int n) => _one(n) ? '$n потез' : '$n потеза';

  /// "мат у 3 потеза", "мат у 21 потезу"; one move is said in other words.
  static String _inMoves(int n) => _one(n) ? 'у $n потезу' : 'у $n потеза';

  // ---- the language ----

  @override
  String get languageCode => 'sr';
  @override
  String get languageName => 'Српски';
  @override
  Map<Role, String> get pieceLetters => const {
    Role.king: 'К',
    Role.queen: 'Д',
    Role.rook: 'Т',
    Role.bishop: 'Л',
    Role.knight: 'С',
  };

  // ---- on several pages ----

  @override
  String sideName(Side side) => side == Side.white ? 'Бели' : 'Црни';
  @override
  String get randomSide => 'Насумично';
  @override
  String get you => 'Ти';
  @override
  String get yourFriend => _friend(null);
  @override
  String get noClock => 'Без сата';
  @override
  String clock({required int minutes, required int seconds}) =>
      seconds == 0 ? '$minutes мин' : '$minutes мин + $seconds сек';
  @override
  String get settings => 'Подешавања';
  @override
  String get tryAgain => 'Покушај поново';
  @override
  String get back => 'Назад';
  @override
  String get keepIt => 'Задржи';
  @override
  String get delete => 'Обриши';
  @override
  String get hint => 'Савет';
  @override
  String get review => 'Анализа';
  @override
  String get howToPlay => 'Како се игра';
  @override
  String get puzzles => 'Задаци';
  @override
  String get pastGames => 'Одигране партије';
  @override
  String get privacyPolicy => 'Политика приватности';

  // ---- opponents ----

  @override
  String levelName(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Почетник',
    OpponentLevel.casual => 'Рекреативац',
    OpponentLevel.club => 'Клупски играч',
    OpponentLevel.strongClub => 'Јак клупски играч',
    OpponentLevel.expert => 'Експерт',
    OpponentLevel.maximum => 'Максимум',
  };
  @override
  String levelAbout(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Још учи. Често оставља фигуре без заштите.',
    OpponentLevel.casual => 'Игра из забаве. Види једноставне претње, остало превиди.',
    OpponentLevel.club => 'Игра као човек из шаховског клуба.',
    OpponentLevel.strongClub => 'Оштрији клупски играч који ретко шта поклања.',
    OpponentLevel.expert => 'Кажњава већину грешака.',
    OpponentLevel.maximum => 'Пуна снага. Рачунај на пораз.',
  };

  // ---- links that open the app ----

  @override
  String get linkNotComplete => 'Овај линк са позивом није цео. Замоли пријатеља да га пошаље поново.';
  @override
  String get finishGameFirst => 'Прво заврши ову партију, па поново додирни линк.';

  // ---- home ----

  @override
  String get newToChess => 'Шах ти је нов? Научи га овде';
  @override
  String continueAgainst(String opponent) => 'Настави против играча $opponent';
  @override
  String get playComputer => 'Играј с рачунаром';
  @override
  String get playFriend => 'Играј с пријатељем';

  // ---- new game ----

  @override
  String get newGame => 'Нова партија';
  @override
  String get startNewGameQuestion => 'Почињеш нову партију?';
  @override
  String unfinishedWillBeDeleted(String opponent) => 'Твоја незавршена партија против играча $opponent биће обрисана.';
  @override
  String get startNew => 'Почни нову';
  @override
  String playAgainst(String opponent) => 'Играј против играча $opponent';
  @override
  String get opponentTitle => 'Противник';
  @override
  String get youPlayTitle => 'Твоја боја';
  @override
  String get clockTitle => 'Сат';

  // ---- every game ----

  @override
  String get more => 'Још';
  @override
  String get board3D => '3D табла';
  @override
  String get board2D => '2D табла';
  @override
  String get openingBoard => 'Табла се отвара';
  @override
  String yourTime(String time) => 'Твоје време $time';
  @override
  String opponentTime(String? opponent, String time) => '${_friend(opponent)}, време $time';
  @override
  String youMoved(MoveParts move) => 'Ти: ${spokenMove(move)}.';
  @override
  String opponentMoved(String? opponent, MoveParts move) => '${_friend(opponent)}: ${spokenMove(move)}.';
  @override
  String sideMoved(Side side, MoveParts move) => '${sideName(side)}: ${spokenMove(move)}.';

  @override
  String spokenMove(MoveParts move) {
    final end = move.mate ? ', мат' : (move.check ? ', шах' : '');
    if (move.castling case final side?) return '${side == CastlingSide.king ? 'мала' : 'велика'} рокада$end';
    final from = switch (move.from) {
      '' => '',
      final square when square.length == 2 => ' са $square',
      final row when int.tryParse(row) != null => ' са реда $row',
      final file => ' са линије $file',
    };
    final becomes = move.promotion == null ? '' : ', постаје ${_piece(move.promotion!)}';
    return '${_piece(move.role)}$from ${move.takes ? 'узима на' : 'на'} ${move.to!.name}$becomes$end';
  }

  @override
  String yourMove(Side you, {required bool check}) =>
      check ? 'Играш ${_withSide(you)}, у шаху си' : 'Играш ${_withSide(you)}, твој потез';
  @override
  String get lookingBack => 'Ранији потез. Додирни таблу за повратак';
  @override
  String get takeBack => 'Врати потез';
  @override
  String get offerDraw => 'Понуди реми';
  @override
  String get claimDraw => 'Затражи реми';
  @override
  String get resign => 'Предај';
  @override
  String get resignQuestion => 'Предајеш партију?';
  @override
  String get choosePromotion => 'Изабери фигуру за свог пешака';
  @override
  String promoteTo(Role role) => 'Претвори у ${_pieceTaken(role)}';

  @override
  String resultTitle({required bool? won, required String? opponent}) => switch (won) {
    null => 'Реми',
    true => 'Победа је твоја',
    false => '${_friend(opponent)} побеђује',
  };
  @override
  String resultWhy(GameEnd end, {required bool won, required String? opponent}) => switch (end) {
    GameEnd.checkmate => 'Шах-мат',
    GameEnd.stalemate => 'Пат: нема дозвољеног потеза, а нема ни шаха',
    GameEnd.resignation => won ? '${_friend(opponent)} предаје партију' : 'Партија је предата',
    GameEnd.timeout => won ? 'Противнику је истекло време' : 'Истекло ти је време',
    GameEnd.timeoutDraw => 'Време је истекло, али је остало премало фигура за победу',
    GameEnd.agreement => 'Договор оба играча',
    GameEnd.threefold || GameEnd.fivefold => 'Иста позиција се поновила више пута',
    GameEnd.fiftyMoves => 'Педесет потеза без узимања и без потеза пешаком',
    GameEnd.seventyFiveMoves => 'Седамдесет пет потеза без узимања и без потеза пешаком',
    GameEnd.insufficientMaterial => 'Остало је премало фигура за победу',
    GameEnd.abandoned => won ? '${_friend(opponent)} напушта партију' : 'Партија је напуштена',
  };

  @override
  String refusal(Refusal r) {
    String by() => '${_piece(r.byRole!)} на ${r.by!.name}';
    String byFirst() => '${_pieceFirst(r.byRole!)} на ${r.by!.name}';
    return switch (r.kind) {
      RefusalKind.kingsTouch => 'Други краљ је одмах до ${r.target!.name}. Два краља се никад не смеју додирнути.',
      RefusalKind.kingGuarded => '${byFirst()} чува ${r.target!.name}.',
      RefusalKind.inCheck => 'Прво спаси краља: ${by()} даје шах.',
      RefusalKind.doubleCheck => 'Две фигуре дају шах. Само краљ може да се помери.',
      RefusalKind.pinned => 'Ова фигура штити твог краља од ${_pieceFrom(r.byRole!)} на ${r.by!.name}.',
      RefusalKind.ownPiece => 'Ту стоји твоја фигура.',
      RefusalKind.blocked => 'Фигура на ${r.at!.name} је на путу.',
      RefusalKind.pawnBlocked => 'Пешаку је пут затворен. Право испред себе не може да узме.',
      RefusalKind.pawnDiagonal => 'Пешак иде укосо само кад нешто узима.',
      RefusalKind.pawnTwice => 'Пешак сме два поља само првим потезом.',
      RefusalKind.enPassantLate => 'Ан пасан важи само одмах после потеза за два поља.',
      RefusalKind.castlingGone => 'Нема рокаде: краљ или овај топ се већ померао.',
      RefusalKind.castlingNoRook => 'Нема рокаде: у том углу нема твог топа.',
      RefusalKind.castlingBlocked => 'Рокада још не може: фигура на ${r.at!.name} је на путу.',
      RefusalKind.castlingInCheck => 'Под шахом нема рокаде: ${by()} напада краља.',
      RefusalKind.castlingThrough => 'Нема рокаде: ${by()} чува ${r.at!.name}.',
      RefusalKind.pattern => switch (r.role) {
        Role.pawn => 'Пешак иде право напред, а узима укосо.',
        Role.knight => 'Скакач иде два поља право и једно у страну.',
        Role.bishop => 'Ловац иде само укосо.',
        Role.rook => 'Топ иде само право.',
        Role.queen => 'Дама иде право или укосо.',
        Role.king => 'Краљ иде само једно поље.',
      },
      RefusalKind.stuck => switch (r.role) {
        Role.pawn => 'Овај пешак сада не може да се помери.',
        Role.knight => 'Овај скакач сада не може да се помери.',
        Role.bishop => 'Овај ловац сада не може да се помери.',
        Role.rook => 'Овај топ сада не може да се помери.',
        Role.queen => 'Ова дама сада не може да се помери.',
        Role.king => 'Краљ сада нема сигурно поље.',
      },
    };
  }

  // ---- a game against the computer ----

  @override
  String computerAt(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Рачунар, почетнички ниво',
    OpponentLevel.casual => 'Рачунар, рекреативни ниво',
    OpponentLevel.club => 'Рачунар, клупски ниво',
    OpponentLevel.strongClub => 'Рачунар, јак клупски ниво',
    OpponentLevel.expert => 'Рачунар, експертски ниво',
    OpponentLevel.maximum => 'Рачунар, највиши ниво',
  };
  @override
  String thinking(String opponent) => '$opponent размишља';
  @override
  String wantsToPlayOn(String opponent) => '$opponent жели да игра даље.';
  @override
  String stoppedThinking(String opponent) => '$opponent више не размишља.';
  @override
  String foundNoMove(String opponent) => '$opponent не налази потез.';
  @override
  String opponentWillWin(String opponent) => '$opponent ће победити.';
  @override
  String get keepPlaying => 'Играј даље';
  @override
  String get noHint => 'Сада нема савета.';
  @override
  String hintFrom(Role piece, Square from) => switch (piece) {
    Role.queen => 'Савет: погледај своју даму на ${from.name}',
    _ => 'Савет: погледај свог ${_pieceTaken(piece)} на ${from.name}',
  };
  @override
  String hintTo(Role piece, Square from, Square to) => 'Савет: ${_piece(piece)} са ${from.name} на ${to.name}';

  // ---- past games ----

  @override
  String get noPastGames => 'Овде стоје завршене партије, спремне за анализу.';
  @override
  String get deleteGame => 'Обриши ову партију';
  @override
  String get deleteGameQuestion => 'Обрисати ову партију?';
  @override
  String get cannotBeBroughtBack => 'После тога се не може вратити.';
  @override
  String get showOlderGames => 'Прикажи старије партије';
  @override
  String pastGameTitle({required bool? won, required String? opponent}) => switch (won) {
    null => opponent == null ? 'Реми с пријатељем' : 'Реми с играчем $opponent',
    true => opponent == null ? 'Победа против пријатеља' : 'Победа против играча $opponent',
    false => opponent == null ? 'Пораз од пријатеља' : 'Пораз од играча $opponent',
  };

  @override
  String pastGameAbout({required String date, required Side you, required int moves}) =>
      '$date, ${_side(you)}, ${_moves(moves)}';

  // ---- review ----

  @override
  String reviewAgainst(String? opponent) =>
      opponent == null ? 'Анализа партије с пријатељем' : 'Анализа партије: $opponent';
  @override
  String get goingThroughGame => 'Прегледа се твоја партија';
  @override
  String get reviewProgress => 'Напредак анализе';
  @override
  String get reviewStopped => 'Анализа је прекинута. Покушај поново.';
  @override
  String get startOfGame => 'Почетак партије';
  @override
  String moveLabel(MoveLabel label) => switch (label) {
    MoveLabel.best => 'Најбољи потез',
    MoveLabel.good => 'Добар потез',
    MoveLabel.inaccuracy => 'Непрецизност',
    MoveLabel.mistake => 'Грешка',
    MoveLabel.blunder => 'Груба грешка',
    MoveLabel.forced => 'Једини потез',
    MoveLabel.book => 'Отварање',
  };
  @override
  String get checkingMove => 'Проверава се твој потез';
  @override
  String findBetterMove(Side side) => 'Нађи бољи потез за ${_forSide(side)}.';
  @override
  String get thatIsBest => 'Да, то је најбољи потез.';
  @override
  String get worksAsWell => 'Добар потез. Може и тако.';
  @override
  String get somethingBetter => 'Има нешто боље. Пробај други потез.';
  @override
  String get moveNotChecked => 'Тај потез није могао да се провери. Покушај поново.';
  @override
  String get showBetterMove => 'Бољи потез';
  @override
  String get hideBetterMove => 'Сакриј потез';
  @override
  String get stopTrying => 'Прекини покушај';
  @override
  String get tryMoveAgain => 'Пробај поново';
  @override
  String get accuracy => 'Прецизност';
  @override
  String opponentColumn(String? opponent) => opponent ?? 'пријатељ';
  @override
  String get inaccuracies => 'Непрецизности';
  @override
  String get mistakes => 'Грешке';
  @override
  String get blunders => 'Грубе грешке';
  @override
  String percent(int n) => '$n%';
  @override
  String spokenPercent(int n) => '$n посто';
  @override
  String whitesChance(int percent) => 'Шансе белог за победу: $percent%';
  @override
  String get whitesChanceByMove => 'Шансе белог за победу, потез по потез';
  @override
  String get firstPosition => 'Прва позиција';
  @override
  String get previousMove => 'Претходни потез';
  @override
  String get nextMove => 'Следећи потез';
  @override
  String get lastPosition => 'Последња позиција';

  // ---- the sentences of the review ----

  @override
  String get thatIsCheckmate => 'То је шах-мат.';
  @override
  String get onlyLegalMove => 'Ово је био једини дозвољен потез.';
  @override
  String get knownOpeningMove => 'Ово је познат потез из отварања.';
  @override
  String get bestMoveHere => 'Ово је најбољи потез у овој позицији.';
  @override
  String get asGoodAsBest => 'Ово је скоро једнако добро као најбољи потез.';
  @override
  String goodMove({String? better}) =>
      better == null ? 'Ово је добар потез.' : 'Ово је добар потез, мада је потез $better био мало бољи.';
  @override
  String badMove(MoveLabel label, {String? better}) {
    final blunder = label == MoveLabel.blunder;
    final verdict = switch (label) {
      MoveLabel.blunder => 'Ово је груба грешка',
      MoveLabel.mistake => 'Ово је грешка',
      _ => 'Ово је мала непрецизност',
    };
    if (better == null) return '$verdict.';
    return '$verdict; потез $better је био ${blunder ? 'много бољи' : 'бољи'}.';
  }

  @override
  String get endsInStalemate => 'Ово је пат, па се партија завршава ремијем.';
  @override
  String get nobodyCanWin => 'Сада ниједна страна нема довољно фигура за победу.';
  @override
  String letsMate(Side side, int moves) => moves == 1
      ? 'После овога ${_side(side)} може да матира следећим потезом.'
      : 'После овога ${_side(side)} сигурно матира ${_inMoves(moves)}.';
  @override
  String wasCheckmate(String move) => 'Потез $move би дао мат.';
  @override
  String couldHaveMated(Side side, int moves, {String? first}) => moves == 1
      ? '${sideName(side)} је могао да матира ${first == null ? 'једним потезом' : 'потезом $first'}.'
      : '${sideName(side)} је могао сигурно да матира ${_inMoves(moves)}'
            '${first == null ? '' : ', почев од потеза $first'}.';
  @override
  String letsWin(Side side, Prize prize) {
    final start = 'После овога ${_side(side)} може';
    return switch (prize) {
      PieceWon() => '$start да освоји ${_won(prize)}.',
      PawnPromoted() => '$start да промовише пешака.',
      MaterialWon() => '$start да освоји материјал.',
    };
  }

  @override
  String couldHaveWon(Side side, Prize prize, {required String best, required bool takes}) {
    final start = '${sideName(side)} је могао', how = takes ? ' потезом $best' : ', почев од потеза $best';
    return switch (prize) {
      PieceWon() => '$start да освоји ${_won(prize)}$how.',
      PawnPromoted() => '$start да промовише пешака$how.',
      MaterialWon() => '$start да освоји материјал$how.',
    };
  }

  static String _won(PieceWon won) {
    final where = won.square == null ? '' : ' на ${won.square!.name}';
    final price = won.paid == null ? '' : ' за ${_pieceTaken(won.paid!)}';
    return '${_pieceTaken(won.role)}$where$price';
  }

  // ---- the boards, for screen readers ----

  @override
  String pieceName(Piece piece) {
    final white = piece.color == Side.white;
    return switch (piece.role) {
      Role.pawn => white ? 'Бели пешак' : 'Црни пешак',
      Role.knight => white ? 'Бели скакач' : 'Црни скакач',
      Role.bishop => white ? 'Бели ловац' : 'Црни ловац',
      Role.rook => white ? 'Бели топ' : 'Црни топ',
      Role.queen => white ? 'Бела дама' : 'Црна дама',
      Role.king => white ? 'Бели краљ' : 'Црни краљ',
    };
  }

  @override
  String squareName(Square square, Piece? piece) => switch (piece) {
    null => '${square.name}, празно',
    Piece(color: Side.white, :final role) => '${square.name}, ${_whitePiece(role)}',
    Piece(:final role) => '${square.name}, ${_blackPiece(role)}',
  };

  @override
  String? squareHint({required bool target, required bool check, Suggested? suggested}) {
    final all = [
      if (target) 'Може овде' else if (check) 'У шаху',
      if (suggested == Suggested.piece) 'Предложена фигура' else if (suggested == Suggested.square) 'Предложено поље',
    ];
    return all.isEmpty ? null : all.join(', ');
  }

  // ---- puzzles ----

  @override
  String get kindOfPuzzle => 'Врста задатака';
  @override
  String puzzleTheme(PuzzleTheme theme) => switch (theme) {
    PuzzleTheme.any => 'Сви',
    PuzzleTheme.mate => 'Мат',
    PuzzleTheme.fork => 'Виљушка',
    PuzzleTheme.pin => 'Везивање и ражањ',
    PuzzleTheme.discovered => 'Откривени напад',
    PuzzleTheme.sacrifice => 'Жртва',
    PuzzleTheme.defence => 'Одбрана',
    PuzzleTheme.endgame => 'Завршница',
  };
  @override
  String get watchMove => 'Погледај потез';
  @override
  String findBestMove(Side side) => 'Нађи најбољи потез за ${_forSide(side)}';
  @override
  String get goodKeepGoing => 'Добро. Само настави';
  @override
  String get notThatOne => 'Није тај. Покушај поново';
  @override
  String get solved => 'Решено';
  @override
  String get thisIsSolution => 'Ово је решење';
  @override
  String get thatWasSolution => 'То је било решење';
  @override
  String get allPuzzlesDone => 'Урађени су сви задаци ове врсте';
  @override
  String get puzzleNotOpened => 'Задатак није могао да се отвори';
  @override
  String puzzleRating(int rating, {int? change}) {
    final by = change == null || change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change)';
    return 'Твој рејтинг у задацима: $rating$by';
  }

  @override
  String get nextPuzzle => 'Следећи задатак';
  @override
  String get startOver => 'Почни испочетка';
  @override
  String get solution => 'Решење';

  // ---- settings ----

  @override
  String get languageTitle => 'Језик';
  @override
  String get automaticLanguage => 'Аутоматски';
  @override
  String get lookTitle => 'Изглед';
  @override
  String look(Look look) => switch (look) {
    Look.window => 'Светлост с прозора',
    Look.porcelain => 'Порцелан и мастило',
    Look.quarry => 'Каменолом',
  };
  @override
  String get boardTitle => 'Табла';
  @override
  String get detailTitle => 'Квалитет 3D приказа';
  @override
  String get detailAuto => 'Аутоматски';
  @override
  String get detailHigh => 'Висок';
  @override
  String get detailMedium => 'Средњи';
  @override
  String get detailLow => 'Низак';
  @override
  String get playingTitle => 'Игра';
  @override
  String get showTargets => 'Покажи куда фигура може';
  @override
  String get showCoordinates => 'Слова и бројеви на 2D табли';
  @override
  String get alwaysQueen => 'У партијама пешак увек постаје дама';
  @override
  String get soundTitle => 'Звук и додир';
  @override
  String get sound => 'Звук';
  @override
  String get vibration => 'Вибрација';

  // ---- the chess school ----

  @override
  String get learn => 'Учи шах';
  @override
  String get schoolTitle => 'Шаховска школа';
  @override
  String get schoolNotOpened => 'Лекције нису могле да се отворе.';
  @override
  String get startHere => 'Почни овде';
  @override
  String get goOnHere => 'Твоја следећа лекција';
  @override
  String get allLessonsDone => 'Све лекције су завршене. Врати се на било коју кад год пожелиш.';
  @override
  String lessonsDone(int done, int all) => '$done од $all';
  @override
  String stars(int n) => n == 1 ? '1 звездица од 3' : (n == 0 ? '0 звездица од 3' : '$n звездице од 3');
  @override
  String lessonStep(int step, int all) => 'Корак $step од $all';
  @override
  String get previousStep => 'Корак назад';
  @override
  String get lessonWrong => 'Није тај. Покушај поново.';
  @override
  String get lessonRight => 'Тачно!';
  @override
  String get chooseShown => 'Изабери један од потеза са стрелицом.';
  @override
  String wouldBeTaken(Square square, Role by) => 'Пажљиво: на ${square.name} може да те узме ${_piece(by)}.';
  @override
  String get shownByArrow => 'Стрелица показује потез. Одиграј га.';
  @override
  String collected({required int moves, required int fewest}) =>
      moves == fewest ? '${_moves(moves)}. Брже не може нико!' : '${_moves(moves)}. Може и за ${_moves(fewest)}.';
  @override
  String get startAgain => 'Почни поново';
  @override
  String get lessonDone => 'Лекција је завршена!';
  @override
  String get lessonAgain => 'Још једном';
  @override
  String get nextLesson => 'Следећа лекција';
  @override
  String get backToSchool => 'Све лекције';
  @override
  String get practise => 'Вежбај на задацима';

  // ---- how to play ----

  @override
  String howToTitle(HowTo part) => switch (part) {
    HowTo.aim => 'Циљ',
    HowTo.pawn => 'Пешак',
    HowTo.knight => 'Скакач',
    HowTo.bishop => 'Ловац',
    HowTo.rook => 'Топ',
    HowTo.queen => 'Дама',
    HowTo.king => 'Краљ',
    HowTo.castling => 'Рокада',
    HowTo.enPassant => 'Ан пасан',
    HowTo.draws => 'Реми',
  };
  @override
  String howToText(HowTo part) => switch (part) {
    HowTo.aim =>
      'Нападни краља тако да не може да побегне. То је шах-мат, и ту је крај партије. '
          'Овде топ напада дуж горњег реда, а сваки излаз је затворен.',
    HowTo.pawn =>
      'Иде једно поље напред, а са почетног поља може и два. Узима укосо. '
          'На последњем реду постаје фигура коју изабереш, најчешће дама.',
    HowTo.knight => 'Скаче у облику слова Г: два поља у једном правцу и једно у страну. Једини прескаче друге фигуре.',
    HowTo.bishop => 'Иде укосо, колико год хоће.',
    HowTo.rook => 'Иде право, колико год хоће.',
    HowTo.queen => 'Иде и као топ и као ловац. То је твоја најјача фигура.',
    HowTo.king => 'Иде једно поље у било ком правцу, али никад на нападнуто поље. Чувај га.',
    HowTo.castling =>
      'Једном у партији краљ иде два поља ка топу, а топ прескаче на његову другу страну. '
          'Ниједан од њих се пре тога не сме померати, између њих не сме бити фигура, а краљ не сме бити у шаху, '
          'прећи преко нападнутог поља ни завршити у шаху.',
    HowTo.enPassant =>
      'Кад противнички пешак пређе два поља и стане одмах поред твог, смеш да га узмеш као да је прешао само једно. '
          'То можеш само већ следећим потезом.',
    HowTo.draws =>
      'Нико не побеђује кад играч који није у шаху нема дозвољен потез (пат, приказан овде), кад остане премало '
          'фигура, кад се иста позиција појави три пута, или после педесет потеза без узимања и без потеза пешаком.',
  };

  // ---- about ----

  @override
  String get about => 'О апликацији';
  @override
  String get aboutLicence =>
      '$appName је слободан програм отвореног кода под лиценцом GNU General Public License, верзија 3. '
      'Смеш да га користиш, проучаваш, делиш и да мењаш његов код. Долази без икакве гаранције. '
      'Име, лого и цртежи нису део те лиценце. '
      'Цртеже смеш да делиш даље неизмењене, заједно са апликацијом.';
  @override
  String get sourceCode => 'Изворни код';
  @override
  String get enginesTitle => 'Шаховски програми';
  @override
  String get aboutEngines =>
      'Stockfish и Fairy-Stockfish, аутори: Stockfish developers и Fabian Fichter (GPL 3).\n'
      'Leela Chess Zero, аутори: LCZero authors (GPL 3).\n'
      'Maia, мрежа која игра као људи, пројекат Maia Chess (GPL 3).';
  @override
  String get rulesTitle => 'Правила и формуле';
  @override
  String get aboutRules =>
      'Шаховска правила: dartchess, из пројекта Lichess (GPL 3). '
      'Прецизност у анализи рачуна се по методи коју је објавио Lichess.';
  @override
  String get aboutPuzzles => 'Изабрани из слободне збирке задатака на lichess.org (CC0).';
  @override
  String get privacyTitle => 'Приватност';
  @override
  String get aboutPrivacy =>
      'Партије против рачунара, задаци, лекције, анализе и подешавања остају на овом телефону. '
      'Партије с пријатељима иду преко нашег сервера у Немачкој. Он чува име и слику које изабереш, '
      'насумичан број играча и потезе. Завршене партије с пријатељима тамо се бришу после 30 дана. '
      'Ако твој телефон прави резервне копије, у њима су твоје партије, анализе и напредак у задацима и лекцијама.';
  @override
  String get allLicences => 'Све лиценце';

  // ---- friend games: the player ----

  @override
  String get chooseYourPlayer => 'Изабери свог играча';
  @override
  String get yourPlayer => 'Твој играч';
  @override
  String get howFriendSeesYou => 'Овако те види пријатељ. Регистрација није потребна.';
  @override
  String get howFriendSeesYouInvited =>
      'Пријатељ те зове на партију. Прво изабери како ће те видети. Регистрација није потребна.';
  @override
  String get playerGone => 'Твој онлајн играч више не постоји. Направи новог.';
  @override
  String get nameTitle => 'Име';
  @override
  String get otherNames => 'Друга имена';
  @override
  String get pictureTitle => 'Слика';
  @override
  String avatar(String name) => switch (name) {
    'fox' => 'лисица',
    'owl' => 'сова',
    'otter' => 'видра',
    'bear' => 'медвед',
    'hare' => 'зец',
    'wolf' => 'вук',
    'heron' => 'чапља',
    'badger' => 'јазавац',
    'lynx' => 'рис',
    'seal' => 'фока',
    'crane' => 'ждрал',
    'stag' => 'јелен',
    'turtle' => 'корњача',
    'raven' => 'гавран',
    'moth' => 'ноћни лептир',
    'koi' => 'кои шаран',
    _ => name,
  };
  @override
  String get save => 'Сачувај';
  @override
  String get next => 'Даље';
  @override
  String get serverKeeps =>
      'Твој играч и партије с пријатељима чувају се на нашем серверу у Немачкој. Пријатељ види и да ли имаш везу са '
      'сервером. Играч који се не користи 12 месеци биће обрисан.';
  @override
  String get yourDataTitle => 'Твоји подаци';
  @override
  String get deletionCodeAbout =>
      'Овим кодом можеш да обришеш своје онлајн податке преко интернета, чак и без овог телефона. '
      'Чувај га на сигурном месту и никоме га не дај.';
  @override
  String get deleteOnlineData => 'Обриши моје онлајн податке';
  @override
  String get deleteOnlineDataQuestion => 'Обрисати твоје онлајн податке?';
  @override
  String deleteOnlineDataAbout({required bool openGame}) =>
      'Твој онлајн играч се брише са сервера, а твоје име и слика уклањају се из тамошњих партија с пријатељима. '
      'Твој пријатељ још највише 30 дана може да види потезе, а завршене партије остају и на телефону твог пријатеља. '
      'Партије на овом телефону остају. '
      '${!openGame ? '' : 'Партија с пријатељем која још траје биће изгубљена. Ако желиш да је сачуваш, прво отвори своју последњу партију. '}'
      'Ово се не може поништити.';
  @override
  String get playerNotOpened =>
      'Овај телефон није могао да отвори твог сачуваног играча. '
      'Ако се то понавља, почни с новим. Партије на овом телефону остају.';
  @override
  String oldPlayerDeleted(String page) =>
      'Стари играч на серверу брише се сам после 12 месеци без партија с пријатељима. '
      'Његовим кодом за брисање можеш да га обришеш одмах на страници $page.';
  @override
  String get startWithNewPlayer => 'Почни с новим играчем';
  @override
  String get wentWrongHere => 'Нешто није успело на овом телефону. Покушај поново.';

  @override
  String onlineError(OnlineError error) => switch (error) {
    OnlineError.badRequest ||
    OnlineError.tooLarge => 'Нешто у овом захтеву није у реду. Ажурирај апликацију и покушај поново.',
    OnlineError.unauthorized => 'Твој онлајн играч више не постоји. Новог можеш да направиш кад год желиш.',
    OnlineError.notFound => 'Ова партија или позив више не постоји. Позив важи 24 сата.',
    OnlineError.ownInvite => 'Ово је твој позив. Пошаљи га пријатељу да бисте играли.',
    OnlineError.inviteUsed => 'Неко је већ искористио овај позив. Замоли пријатеља за нови.',
    OnlineError.alreadyStarted => 'Партија је почела. Можеш само да је предаш.',
    OnlineError.rateLimited => 'То је било много одједном. Сачекај један минут.',
    OnlineError.unavailable => 'Сервер за партије не одговара. Покушај поново мало касније.',
    OnlineError.offline => 'Тренутно нема везе.',
    OnlineError.replaced => 'Ова партија је отворена на другом екрану.',
    OnlineError.closed => 'Партија је затворена.',
    OnlineError.gameOver => 'Партија је већ завршена.',
    OnlineError.notStarted => 'Партија још није почела.',
    OnlineError.stale => 'Партија је у међувремену отишла даље.',
    OnlineError.outOfOrder => 'Партија још није стигла дотле.',
    OnlineError.notYourTurn => 'На потезу је твој пријатељ.',
    OnlineError.illegalMove => 'Тај потез овде није дозвољен.',
    OnlineError.noOffer => 'Више нема понуде на коју треба одговорити.',
    OnlineError.offerTooSoon => 'Реми можеш поново да понудиш после свог следећег потеза.',
    OnlineError.noClaim => 'То сада не може да се затражи.',
    OnlineError.notFinished => 'Партија још траје.',
    OnlineError.opponentGone => 'Твој пријатељ више не игра онлајн.',
  };

  // ---- friend games: the invite ----

  @override
  String get change => 'Промени';
  @override
  String get openGameTitle => 'Твоја отворена партија';
  @override
  String get continueGame => 'Настави';
  @override
  String get inviteFriendTitle => 'Позови пријатеља';
  @override
  String get sendInviteLink => 'Пошаљи линк за позив';
  @override
  String get howInvitesWork =>
      'Изабери WhatsApp или другу апликацију, па се врати овамо. Партија почиње кад обоје будете у апликацији.';
  @override
  String get invitedTitle => 'Зове те пријатељ?';
  @override
  String get tapLinkInMessage => 'Додирни линк у поруци од пријатеља.';
  @override
  String get haveCode => 'Имам код';
  @override
  String get inviteCode => 'Код позива';
  @override
  String get join => 'Придружи се';
  @override
  String get codeNotComplete => 'Код позива има 8 слова и бројева.';
  @override
  String inviteByLink(Uri link) => 'Играј шах са мном у апликацији $appName. Додирни линк за почетак:\n$link';
  @override
  String inviteByCode(String code) => 'Играј шах са мном. Упиши овај код у апликацији $appName: $code';
  @override
  String get waitingForFriend => 'Чекамо твог пријатеља';
  @override
  String get howToSendLink =>
      'Пошаљи линк једном пријатељу и врати се овамо. Партија почиње чим га пријатељ додирне и обоје будете у '
      'апликацији. Линк важи 24 сата.';
  @override
  String get sendLink => 'Пошаљи линк';
  @override
  String get copyLink => 'Копирај линк';
  @override
  String get copied => 'Копирано';
  @override
  String linkFails(String code) => 'Ако линк не отвори апликацију, пријатељ може да упише овај код: $code';
  @override
  String linkFailsSpoken(String code) => 'Ако линк не отвори апликацију, пријатељ може да упише код $code';
  @override
  String get cancelInvite => 'Откажи позив';
  @override
  String get friendsInvite => 'Позив од пријатеља';
  @override
  String wantsToPlay(String? friend) => '${_friend(friend)} жели да игра шах с тобом';
  @override
  String youPlay(Side side) => 'Играш ${_withSide(side)} фигурама';
  @override
  String clockEach({required int minutes, required int seconds}) =>
      '${clock(minutes: minutes, seconds: seconds)} по играчу';
  @override
  String get ownInviteCancelled => 'Твој послати позив се тиме отказује.';
  @override
  String get play => 'Играј';
  @override
  String get friendInOtherGame => 'У твојој другој партији већ чека пријатељ. Прво одиграј њу.';
  @override
  String get inviteGoneOtherGame => 'Овај позив више не постоји. Али имаш отворену другу партију с пријатељем.';
  @override
  String get goToOtherGame => 'Иди на другу партију';
  @override
  String get alreadyPlayed => 'Ова партија је већ одиграна.';

  // ---- friend games: the game ----

  @override
  String get connecting => 'Повезивање';
  @override
  String get noAnswerYet => 'Још нема одговора. Провери везу с интернетом.';
  @override
  String get noConnectionTrying => 'Тренутно нема везе. Покушавамо поново.';
  @override
  String get reconnecting => 'Поновно повезивање';
  @override
  String get playHere => 'Играј овде';
  @override
  String get almostReady => 'Скоро спремно';
  @override
  String friendNotHere(String? friend) =>
      '${_friend(friend)} тренутно није у апликацији. Партија почиње чим обоје будете ту.';
  @override
  String get writeToFriend =>
      'Апликација не шаље поруке. Напиши пријатељу: „Чекам те, отвори $appName.“ '
      'Можеш да изађеш са ове странице и вратиш се.';
  @override
  String get leaveGame => 'Напусти партију';
  @override
  String get notConnected => 'Тренутно без везе';
  @override
  String waitingFor(String? friend, {required Side you}) =>
      'Играш ${_withSide(you)}, на потезу је ${friend ?? 'твој пријатељ'}';
  @override
  String offersDraw(String? friend) => '${_friend(friend)} нуди реми';
  @override
  String get drawOffered => 'Реми је понуђен';
  @override
  String friendAway(String? friend, {required int seconds}) =>
      '${_friend(friend)} није ту. Победу можеш да затражиш за $seconds сек';
  @override
  String friendAwaySpoken(String? friend) =>
      '${_friend(friend)} није ту. Победу можеш да затражиш после једног минута.';
  @override
  String friendStillAway(String? friend) => '${_friend(friend)} још није ту. Сада можеш да затражиш победу';
  @override
  String wantsRematch(String? friend) => '${_friend(friend)} жели реванш';
  @override
  String get rematch => 'Реванш';
  @override
  String get rematchAsked => 'Понуђено';
  @override
  String get accept => 'Прихвати';
  @override
  String get acceptRematch => 'Прихвати реванш';
  @override
  String get acceptDraw => 'Прихвати реми';
  @override
  String get decline => 'Одбиј';
  @override
  String get declineDraw => 'Одбиј реми';
  @override
  String get claimWin => 'Узми победу';
  @override
  String get claimWinSpoken => 'Затражи победу';
  @override
  String get no => 'Не';
}
