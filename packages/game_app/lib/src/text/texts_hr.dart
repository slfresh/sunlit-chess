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

/// Croatian. Nothing here says whether the player or a friend is a man or a woman: no past tense about people, only the
/// present tense, nouns and forms like "je predana" that belong to the game.
class TextsHr implements Texts {
  const TextsHr();

  // ---- words in their cases, always whole ----

  static String _friend(String? name) => name ?? 'Tvoj prijatelj';

  /// Who sits, stands or takes: "top na e8".
  static String _piece(Role role) => switch (role) {
    Role.pawn => 'pješak',
    Role.knight => 'skakač',
    Role.bishop => 'lovac',
    Role.rook => 'top',
    Role.queen => 'dama',
    Role.king => 'kralj',
  };

  /// "od topa".
  static String _pieceGenitive(Role role) => switch (role) {
    Role.pawn => 'pješaka',
    Role.knight => 'skakača',
    Role.bishop => 'lovca',
    Role.rook => 'topa',
    Role.queen => 'dame',
    Role.king => 'kralja',
  };

  /// "uzima topa", "za topa", "u topa".
  static String _pieceAccusative(Role role) => switch (role) {
    Role.pawn => 'pješaka',
    Role.knight => 'skakača',
    Role.bishop => 'lovca',
    Role.rook => 'topa',
    Role.queen => 'damu',
    Role.king => 'kralja',
  };

  static String _whitePiece(Role role) => switch (role) {
    Role.pawn => 'bijeli pješak',
    Role.knight => 'bijeli skakač',
    Role.bishop => 'bijeli lovac',
    Role.rook => 'bijeli top',
    Role.queen => 'bijela dama',
    Role.king => 'bijeli kralj',
  };

  static String _blackPiece(Role role) => switch (role) {
    Role.pawn => 'crni pješak',
    Role.knight => 'crni skakač',
    Role.bishop => 'crni lovac',
    Role.rook => 'crni top',
    Role.queen => 'crna dama',
    Role.king => 'crni kralj',
  };

  /// In the middle of a sentence.
  static String _side(Side side) => side == Side.white ? 'bijeli' : 'crni';
  static String _sideGenitive(Side side) => side == Side.white ? 'bijelog' : 'crnog';

  /// "protiv Nore". The computer players have names that can be bent; a friend's name stays as it is behind "igrača".
  static String _against(String? name) => switch (name) {
    null => 'protiv prijatelja',
    'Pip' => 'protiv Pipa',
    'Nora' => 'protiv Nore',
    'Theo' => 'protiv Thea',
    'Ines' => 'protiv Ines',
    'Viktor' => 'protiv Viktora',
    'Atlas' => 'protiv Atlasa',
    _ => 'protiv igrača $name',
  };

  /// 1, 21, 31 take [one]; 2 to 4, 22 to 24 take [few]; everything else, 11 to 14 too, takes [many].
  static String _count(int n, String one, String few, String many) {
    final last = n % 10, teen = n % 100 >= 11 && n % 100 <= 14;
    return '$n ${teen
        ? many
        : last == 1
        ? one
        : last >= 2 && last <= 4
        ? few
        : many}';
  }

  static String _moves(int n) => _count(n, 'potez', 'poteza', 'poteza');

  /// "u 21 potezu", "u 5 poteza".
  static String _inMoves(int n) => 'u ${_count(n, 'potezu', 'poteza', 'poteza')}';

  // ---- the language ----

  @override
  String get languageCode => 'hr';
  @override
  String get languageName => 'Hrvatski';
  @override
  Map<Role, String> get pieceLetters => const {
    Role.king: 'K',
    Role.queen: 'D',
    Role.rook: 'T',
    Role.bishop: 'L',
    Role.knight: 'S',
  };

  // ---- the boards, for screen readers ----

  @override
  String pieceName(Piece piece) => piece.color == Side.white
      ? switch (piece.role) {
          Role.pawn => 'Bijeli pješak',
          Role.knight => 'Bijeli skakač',
          Role.bishop => 'Bijeli lovac',
          Role.rook => 'Bijeli top',
          Role.queen => 'Bijela dama',
          Role.king => 'Bijeli kralj',
        }
      : switch (piece.role) {
          Role.pawn => 'Crni pješak',
          Role.knight => 'Crni skakač',
          Role.bishop => 'Crni lovac',
          Role.rook => 'Crni top',
          Role.queen => 'Crna dama',
          Role.king => 'Crni kralj',
        };

  @override
  String squareName(Square square, Piece? piece) => piece == null
      ? '${square.name}, prazno'
      : '${square.name}, ${piece.color == Side.white ? _whitePiece(piece.role) : _blackPiece(piece.role)}';

  @override
  String? squareHint({required bool target, required bool check, Suggested? suggested}) {
    final all = [
      if (target) 'Potez ovamo' else if (check) 'U šahu',
      if (suggested == Suggested.piece) 'Predložena figura' else if (suggested == Suggested.square) 'Predloženo polje',
    ];
    return all.isEmpty ? null : all.join(', ');
  }

  // ---- the sentences of the review ----

  @override
  String get thatIsCheckmate => 'Ovo je šah-mat.';
  @override
  String get onlyLegalMove => 'Ovo je jedini mogući potez.';
  @override
  String get knownOpeningMove => 'Ovo je dobro poznat potez u otvaranju.';
  @override
  String get bestMoveHere => 'Ovo je ovdje najbolji potez.';
  @override
  String get asGoodAsBest => 'Ovo je gotovo jednako dobro kao najbolji potez.';
  @override
  String goodMove({String? better}) =>
      better == null ? 'Ovo je dobar potez.' : 'Ovo je dobar potez, ali malo je bolje $better.';

  @override
  String badMove(MoveLabel label, {String? better}) {
    final verdict = switch (label) {
      MoveLabel.blunder => 'Ovo je gruba greška.',
      MoveLabel.mistake => 'Ovo je greška.',
      _ => 'Ovo je mala nepreciznost.',
    };
    if (better == null) return verdict;
    return label == MoveLabel.blunder ? '$verdict Mnogo je bolje $better.' : '$verdict Bolje je $better.';
  }

  @override
  String get endsInStalemate => 'Ovo je pat, pa partija završava remijem.';
  @override
  String get nobodyCanWin => 'Sada nijedna strana nema dovoljno figura za pobjedu.';
  @override
  String letsMate(Side side, int moves) => moves == 1
      ? 'Nakon ovoga ${_side(side)} može matirati sljedećim potezom.'
      : 'Nakon ovoga ${_side(side)} ima siguran mat ${_inMoves(moves)}.';
  @override
  String wasCheckmate(String move) => 'Potez $move dao bi mat.';

  @override
  String couldHaveMated(Side side, int moves, {String? first}) {
    final mate = 'Za ${_sideGenitive(side)} je ovdje bio moguć siguran mat ${_inMoves(moves)}.';
    return first == null ? mate : '$mate Prvi je potez $first.';
  }

  @override
  String letsWin(Side side, Prize prize) => switch (prize) {
    PieceWon() => 'Nakon ovoga ${_side(side)} osvaja ${_prize(prize)}.',
    PawnPromoted() => 'Nakon ovoga ${_side(side)} može promovirati pješaka.',
    MaterialWon() => 'Nakon ovoga ${_side(side)} osvaja materijal.',
  };

  @override
  String couldHaveWon(Side side, Prize prize, {required String best, required bool takes}) {
    final better = takes ? 'Bolje je bilo $best' : 'Bolje je bilo početi potezom $best';
    return switch (prize) {
      PieceWon() => '$better: tako ${_side(side)} osvaja ${_prize(prize)}.',
      PawnPromoted() => '$better: tako ${_side(side)} promovira pješaka.',
      MaterialWon() => '$better: tako ${_side(side)} osvaja materijal.',
    };
  }

  static String _prize(PieceWon won) {
    final piece = _pieceAccusative(won.role);
    final what = won.square == null ? piece : '$piece na ${won.square!.name}';
    return won.paid == null ? what : '$what za ${_pieceAccusative(won.paid!)}';
  }

  // ---- on several pages ----

  @override
  String sideName(Side side) => side == Side.white ? 'Bijeli' : 'Crni';
  @override
  String get randomSide => 'Nasumično';
  @override
  String get you => 'Ti';
  @override
  String get yourFriend => _friend(null);
  @override
  String get noClock => 'Bez sata';
  @override
  String clock({required int minutes, required int seconds}) =>
      seconds == 0 ? '$minutes min' : '$minutes min + $seconds s';
  @override
  String get settings => 'Postavke';
  @override
  String get tryAgain => 'Pokušaj ponovno';
  @override
  String get back => 'Natrag';
  @override
  String get keepIt => 'Zadrži';
  @override
  String get delete => 'Izbriši';
  @override
  String get hint => 'Savjet';
  @override
  String get review => 'Analiza';
  @override
  String get howToPlay => 'Kako se igra';
  @override
  String get puzzles => 'Zadaci';
  @override
  String get pastGames => 'Odigrane partije';
  @override
  String get privacyPolicy => 'Pravila privatnosti';

  // ---- opponents ----

  @override
  String levelName(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Početnik',
    OpponentLevel.casual => 'Rekreativac',
    OpponentLevel.club => 'Klub',
    OpponentLevel.strongClub => 'Jači klub',
    OpponentLevel.expert => 'Ekspert',
    OpponentLevel.maximum => 'Najjače',
  };
  @override
  String levelAbout(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Još uči. Često ostavlja figure bez obrane.',
    OpponentLevel.casual => 'Igra iz zabave. Vidi jednostavne prijetnje, a ostale propušta.',
    OpponentLevel.club => 'Igra kao čovjek iz šahovskog kluba.',
    OpponentLevel.strongClub => 'Igra oštrije nego prosjek u klubu i rijetko što poklanja.',
    OpponentLevel.expert => 'Kažnjava većinu grešaka.',
    OpponentLevel.maximum => 'Puna snaga. Računaj na poraz.',
  };

  // ---- links that open the app ----

  @override
  String get linkNotComplete => 'Ova poveznica nije potpuna. Zamoli prijatelja da ti je pošalje ponovno.';
  @override
  String get finishGameFirst => 'Prvo završi ovu partiju, a onda ponovno dodirni poveznicu.';

  // ---- home ----

  @override
  String get newToChess => 'Šah ti je nov? Počni ovdje';
  @override
  String continueAgainst(String opponent) => 'Nastavi ${_against(opponent)}';
  @override
  String get playComputer => 'Igraj s računalom';
  @override
  String get playFriend => 'Igraj s prijateljem';

  // ---- new game ----

  @override
  String get newGame => 'Nova partija';
  @override
  String get startNewGameQuestion => 'Početi novu partiju?';
  @override
  String unfinishedWillBeDeleted(String opponent) => 'Tvoja nedovršena partija ${_against(opponent)} bit će izbrisana.';
  @override
  String get startNew => 'Počni novu';
  @override
  String playAgainst(String opponent) => 'Igraj ${_against(opponent)}';
  @override
  String get opponentTitle => 'Protivnik';
  @override
  String get youPlayTitle => 'Tvoja boja';
  @override
  String get clockTitle => 'Sat';

  // ---- every game ----

  @override
  String get more => 'Više';
  @override
  String get board3D => '3D ploča';
  @override
  String get board2D => '2D ploča';
  @override
  String get openingBoard => 'Ploča se otvara';
  @override
  String yourTime(String time) => 'Tvoje vrijeme $time';
  @override
  String opponentTime(String? opponent, String time) => '${_friend(opponent)}, vrijeme $time';
  @override
  String youMoved(MoveParts move) => 'Ti: ${spokenMove(move)}.';
  @override
  String opponentMoved(String? opponent, MoveParts move) => '${_friend(opponent)}: ${spokenMove(move)}.';
  @override
  String sideMoved(Side side, MoveParts move) => '${sideName(side)}: ${spokenMove(move)}.';

  @override
  String spokenMove(MoveParts move) {
    final end = move.mate ? ', mat' : (move.check ? ', šah' : '');
    if (move.castling case final side?) return '${side == CastlingSide.king ? 'mala' : 'velika'} rokada$end';
    final from = move.from.isEmpty ? '' : ' ${move.from}', how = move.takes ? 'uzima na' : 'na';
    final becomes = move.promotion == null ? '' : ', postaje ${_piece(move.promotion!)}';
    return '${_piece(move.role)}$from $how ${move.to!.name}$becomes$end';
  }

  @override
  String yourMove(Side you, {required bool check}) =>
      check ? '${sideName(you)}, tvoj je kralj u šahu' : '${sideName(you)}, tvoj potez';
  @override
  String get lookingBack => 'Gledaš ranije poteze. Dodirni ploču za povratak';
  @override
  String get takeBack => 'Vrati potez';
  @override
  String get offerDraw => 'Ponudi remi';
  @override
  String get claimDraw => 'Zatraži remi';
  @override
  String get resign => 'Predaj';
  @override
  String get resignQuestion => 'Predati ovu partiju?';
  @override
  String get choosePromotion => 'Odaberi figuru za svog pješaka';
  @override
  String promoteTo(Role role) => 'Promocija u ${_pieceAccusative(role)}';

  @override
  String resultTitle({required bool? won, required String? opponent}) => switch (won) {
    null => 'Remi',
    true => 'Pobjeda je tvoja',
    false => '${_friend(opponent)} pobjeđuje',
  };
  @override
  String resultWhy(GameEnd end, {required bool won, required String? opponent}) => switch (end) {
    GameEnd.checkmate => 'Šah-mat',
    GameEnd.stalemate => 'Pat: nema mogućeg poteza, a nema ni šaha',
    GameEnd.resignation => won ? '${_friend(opponent)} predaje partiju' : 'Partija je predana',
    GameEnd.timeout => won ? '${_friend(opponent)} više nema vremena' : 'Isteklo ti je vrijeme',
    GameEnd.timeoutDraw => 'Vrijeme je isteklo, ali za pobjedu je ostalo premalo figura',
    GameEnd.agreement => 'Po dogovoru igrača',
    GameEnd.threefold || GameEnd.fivefold => 'Ista se pozicija ponovila više puta',
    GameEnd.fiftyMoves => 'Pedeset poteza bez uzimanja i bez poteza pješakom',
    GameEnd.seventyFiveMoves => 'Sedamdeset pet poteza bez uzimanja i bez poteza pješakom',
    GameEnd.insufficientMaterial => 'Za pobjedu je ostalo premalo figura',
    GameEnd.abandoned => won ? '${_friend(opponent)} napušta partiju' : 'Partija je napuštena',
  };

  @override
  String refusal(Refusal r) {
    // "top na e8"
    String by() => '${_piece(r.byRole!)} na ${r.by!.name}';
    return switch (r.kind) {
      RefusalKind.kingsTouch => 'Uz polje ${r.target!.name} stoji drugi kralj. Kraljevi se nikad ne smiju dodirivati.',
      RefusalKind.kingGuarded => 'Polje ${r.target!.name} čuva ${by()}.',
      RefusalKind.inCheck => 'Prvo spasi kralja: šah daje ${by()}.',
      RefusalKind.doubleCheck => 'Dvije figure daju šah. Pomaknuti se može samo kralj.',
      RefusalKind.pinned => 'Ova figura štiti tvog kralja od ${_pieceGenitive(r.byRole!)} na ${r.by!.name}.',
      RefusalKind.ownPiece => 'Tamo već stoji tvoja figura.',
      RefusalKind.blocked => 'Na putu je figura na ${r.at!.name}.',
      RefusalKind.pawnBlocked => 'Pješaku je put zatvoren. Ravno ispred sebe ne može uzeti.',
      RefusalKind.pawnDiagonal => 'Pješak ide dijagonalno samo kad uzima figuru.',
      RefusalKind.pawnTwice => 'Pješak smije dva polja naprijed samo u svom prvom potezu.',
      RefusalKind.enPassantLate => 'En passant je moguć samo odmah nakon koraka za dva polja.',
      RefusalKind.castlingGone => 'Nema rokade: kralj ili ovaj top već se micao.',
      RefusalKind.castlingNoRook => 'Nema rokade: u tom kutu nema tvojeg topa.',
      RefusalKind.castlingBlocked => 'Rokada još nije moguća: na putu je figura na ${r.at!.name}.',
      RefusalKind.castlingInCheck => 'Iz šaha se ne može rokirati: kralja napada ${by()}.',
      RefusalKind.castlingThrough => 'Nema rokade: polje ${r.at!.name} čuva ${by()}.',
      RefusalKind.pattern => switch (r.role) {
        Role.pawn => 'Pješak ide ravno naprijed, a uzima dijagonalno.',
        Role.knight => 'Skakač ide dva polja ravno i jedno u stranu.',
        Role.bishop => 'Lovac ide samo dijagonalno.',
        Role.rook => 'Top ide samo ravno.',
        Role.queen => 'Dama ide ravno ili dijagonalno.',
        Role.king => 'Kralj ide samo po jedno polje.',
      },
      RefusalKind.stuck => switch (r.role) {
        Role.pawn => 'Ovaj se pješak sada ne može pomaknuti.',
        Role.knight => 'Ovaj se skakač sada ne može pomaknuti.',
        Role.bishop => 'Ovaj se lovac sada ne može pomaknuti.',
        Role.rook => 'Ovaj se top sada ne može pomaknuti.',
        Role.queen => 'Ova se dama sada ne može pomaknuti.',
        Role.king => 'Kralj sada nema nijedno sigurno polje.',
      },
    };
  }

  // ---- a game against the computer ----

  @override
  String computerAt(OpponentLevel level) => switch (level) {
    OpponentLevel.beginner => 'Računalo, početnička razina',
    OpponentLevel.casual => 'Računalo, rekreativna razina',
    OpponentLevel.club => 'Računalo, klupska razina',
    OpponentLevel.strongClub => 'Računalo, jača klupska razina',
    OpponentLevel.expert => 'Računalo, ekspertna razina',
    OpponentLevel.maximum => 'Računalo, najjača razina',
  };
  @override
  String thinking(String opponent) => '$opponent razmišlja';
  @override
  String wantsToPlayOn(String opponent) => '$opponent želi igrati dalje.';
  @override
  String stoppedThinking(String opponent) => '$opponent više ne razmišlja.';
  @override
  String foundNoMove(String opponent) => '$opponent ne nalazi potez.';
  @override
  String opponentWillWin(String opponent) => 'Partiju dobiva $opponent.';
  @override
  String get keepPlaying => 'Igraj dalje';
  @override
  String get noHint => 'Trenutačno nema savjeta.';
  @override
  String hintFrom(Role piece, Square from) => switch (piece) {
    Role.pawn => 'Savjet: pogledaj svog pješaka na ${from.name}',
    Role.knight => 'Savjet: pogledaj svog skakača na ${from.name}',
    Role.bishop => 'Savjet: pogledaj svog lovca na ${from.name}',
    Role.rook => 'Savjet: pogledaj svog topa na ${from.name}',
    Role.queen => 'Savjet: pogledaj svoju damu na ${from.name}',
    Role.king => 'Savjet: pogledaj svog kralja na ${from.name}',
  };
  @override
  String hintTo(Role piece, Square from, Square to) => 'Savjet: ${_piece(piece)} s ${from.name} na ${to.name}';

  // ---- past games ----

  @override
  String get noPastGames => 'Ovdje se pojavljuju završene partije, spremne za analizu.';
  @override
  String get deleteGame => 'Izbriši ovu partiju';
  @override
  String get deleteGameQuestion => 'Izbrisati ovu partiju?';
  @override
  String get cannotBeBroughtBack => 'Više se ne može vratiti.';
  @override
  String get showOlderGames => 'Prikaži starije partije';
  @override
  String pastGameTitle({required bool? won, required String? opponent}) => switch (won) {
    null => 'Remi ${_against(opponent)}',
    true => 'Pobjeda ${_against(opponent)}',
    false => 'Poraz ${_against(opponent)}',
  };

  @override
  String pastGameAbout({required String date, required Side you, required int moves}) =>
      '$date, ${_side(you)}, ${_moves(moves)}';

  // ---- review ----

  @override
  String reviewAgainst(String? opponent) => 'Analiza partije ${_against(opponent)}';
  @override
  String get goingThroughGame => 'Tvoja se partija analizira';
  @override
  String get reviewProgress => 'Napredak analize';
  @override
  String get reviewStopped => 'Analiza je prekinuta. Pokušaj ponovno.';
  @override
  String get startOfGame => 'Početak partije';
  @override
  String moveLabel(MoveLabel label) => switch (label) {
    MoveLabel.best => 'Najbolji potez',
    MoveLabel.good => 'Dobar potez',
    MoveLabel.inaccuracy => 'Nepreciznost',
    MoveLabel.mistake => 'Greška',
    MoveLabel.blunder => 'Gruba greška',
    MoveLabel.forced => 'Jedini potez',
    MoveLabel.book => 'Otvaranje',
  };
  @override
  String get checkingMove => 'Tvoj se potez provjerava';
  @override
  String findBetterMove(Side side) => 'Nađi bolji potez za ${_sideGenitive(side)}.';
  @override
  String get thatIsBest => 'Da, to je najbolji potez.';
  @override
  String get worksAsWell => 'Dobar potez. I to je u redu.';
  @override
  String get somethingBetter => 'Postoji nešto bolje. Pokušaj drugi potez.';
  @override
  String get moveNotChecked => 'Taj se potez nije mogao provjeriti. Pokušaj ponovno.';
  @override
  String get showBetterMove => 'Pokaži bolji potez';
  @override
  String get hideBetterMove => 'Sakrij bolji potez';
  @override
  String get stopTrying => 'Prekini';
  @override
  String get tryMoveAgain => 'Pokušaj ponovno';
  @override
  String get accuracy => 'Preciznost';
  @override
  String opponentColumn(String? opponent) => opponent ?? 'Prijatelj';
  @override
  String get inaccuracies => 'Nepreciznosti';
  @override
  String get mistakes => 'Greške';
  @override
  String get blunders => 'Grube greške';
  @override
  String percent(int n) => '$n\u00A0%';
  @override
  String spokenPercent(int n) => '$n posto';
  @override
  String whitesChance(int percent) => 'Izgledi bijelog za pobjedu: $percent\u00A0%';
  @override
  String get whitesChanceByMove => 'Izgledi bijelog za pobjedu, potez po potez';
  @override
  String get firstPosition => 'Prva pozicija';
  @override
  String get previousMove => 'Prethodni potez';
  @override
  String get nextMove => 'Sljedeći potez';
  @override
  String get lastPosition => 'Zadnja pozicija';

  // ---- puzzles ----

  @override
  String get kindOfPuzzle => 'Vrsta zadatka';
  @override
  String puzzleTheme(PuzzleTheme theme) => switch (theme) {
    PuzzleTheme.any => 'Svi',
    PuzzleTheme.mate => 'Mat',
    PuzzleTheme.fork => 'Vilica',
    PuzzleTheme.pin => 'Vezanje i ražanj',
    PuzzleTheme.discovered => 'Otkriveni napad',
    PuzzleTheme.sacrifice => 'Žrtva',
    PuzzleTheme.defence => 'Obrana',
    PuzzleTheme.endgame => 'Završnica',
  };
  @override
  String get watchMove => 'Prati potez';
  @override
  String findBestMove(Side side) => 'Nađi najbolji potez za ${_sideGenitive(side)}';
  @override
  String get goodKeepGoing => 'Dobro. Samo nastavi';
  @override
  String get notThatOne => 'Nije taj potez. Pokušaj ponovno';
  @override
  String get solved => 'Riješeno';
  @override
  String get thisIsSolution => 'Ovo je rješenje';
  @override
  String get thatWasSolution => 'To je bilo rješenje';
  @override
  String get allPuzzlesDone => 'Svi su zadaci ove vrste riješeni';
  @override
  String get puzzleNotOpened => 'Zadatak se nije mogao otvoriti';
  @override
  String puzzleRating(int rating, {int? change}) {
    final by = change == null || change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change)';
    return 'Tvoj rejting u zadacima: $rating$by';
  }

  @override
  String get nextPuzzle => 'Sljedeći zadatak';
  @override
  String get startOver => 'Kreni ispočetka';
  @override
  String get solution => 'Rješenje';

  // ---- settings ----

  @override
  String get languageTitle => 'Jezik';
  @override
  String get automaticLanguage => 'Automatski';
  @override
  String get lookTitle => 'Izgled';
  @override
  String look(Look look) => switch (look) {
    Look.window => 'Svjetlo s prozora',
    Look.porcelain => 'Porculan i tinta',
    Look.quarry => 'Kamenolom',
  };
  @override
  String get boardTitle => 'Ploča';
  @override
  String get detailTitle => 'Kvaliteta 3D prikaza';
  @override
  String get detailAuto => 'Automatska';
  @override
  String get detailHigh => 'Visoka';
  @override
  String get detailMedium => 'Srednja';
  @override
  String get detailLow => 'Niska';
  @override
  String get playingTitle => 'Igra';
  @override
  String get showTargets => 'Pokaži kamo figura može ići';
  @override
  String get showCoordinates => 'Slova i brojevi na 2D ploči';
  @override
  String get alwaysQueen => 'U partijama pješak uvijek postaje dama';
  @override
  String get soundTitle => 'Zvuk i vibracija';
  @override
  String get sound => 'Zvuk';
  @override
  String get vibration => 'Vibracija';

  // ---- the chess school ----

  @override
  String get learn => 'Učenje';
  @override
  String get schoolTitle => 'Škola šaha';
  @override
  String get schoolNotOpened => 'Lekcije se nisu mogle otvoriti.';
  @override
  String get startHere => 'Počni ovdje';
  @override
  String get goOnHere => 'Tvoja sljedeća lekcija';
  @override
  String get allLessonsDone => 'Sve su lekcije gotove. Svakoj se možeš vratiti kad god želiš.';
  @override
  String lessonsDone(int done, int all) => '$done od $all';
  @override
  String stars(int n) => '${_count(n, 'zvjezdica', 'zvjezdice', 'zvjezdica')} od 3';
  @override
  String lessonStep(int step, int all) => 'Korak $step od $all';
  @override
  String get previousStep => 'Jedan korak natrag';
  @override
  String get lessonWrong => 'Nije to. Pokušaj ponovno.';
  @override
  String get lessonRight => 'Točno!';
  @override
  String get chooseShown => 'Odaberi jedan od poteza sa strelicom.';
  @override
  String wouldBeTaken(Square square, Role by) => 'Pazi: na ${square.name} može te uzeti ${_piece(by)}.';
  @override
  String get shownByArrow => 'Strelica pokazuje potez. Odigraj ga.';
  @override
  String collected({required int moves, required int fewest}) =>
      moves == fewest ? '${_moves(moves)}. Brže ne može nitko!' : '${_moves(moves)}. Može i u $fewest.';
  @override
  String get startAgain => 'Počni ispočetka';
  @override
  String get lessonDone => 'Lekcija je gotova!';
  @override
  String get lessonAgain => 'Još jednom';
  @override
  String get nextLesson => 'Sljedeća lekcija';
  @override
  String get backToSchool => 'Sve lekcije';
  @override
  String get practise => 'Vježbaj na zadacima';

  // ---- how to play ----

  @override
  String howToTitle(HowTo part) => switch (part) {
    HowTo.aim => 'Cilj igre',
    HowTo.pawn => 'Pješak',
    HowTo.knight => 'Skakač',
    HowTo.bishop => 'Lovac',
    HowTo.rook => 'Top',
    HowTo.queen => 'Dama',
    HowTo.king => 'Kralj',
    HowTo.castling => 'Rokada',
    HowTo.enPassant => 'En passant',
    HowTo.draws => 'Remi',
  };
  @override
  String howToText(HowTo part) => switch (part) {
    HowTo.aim =>
      'Napadni protivničkog kralja tako da ne može pobjeći. To je šah-mat i tada je partija gotova. '
          'Ovdje top napada duž gornjeg reda, a svi su izlazi zatvoreni.',
    HowTo.pawn =>
      'Ide jedno polje naprijed, a s početnog polja može i dva. Uzima dijagonalno. '
          'Na zadnjem redu postaje figura koju odabereš, obično dama.',
    HowTo.knight => 'Skače u obliku slova L: dva polja u jednom smjeru i jedno u stranu. Jedini preskače druge figure.',
    HowTo.bishop => 'Ide dijagonalno, koliko god daleko želi.',
    HowTo.rook => 'Ide ravno, naprijed, natrag i u stranu, koliko god daleko želi.',
    HowTo.queen => 'Kreće se kao top i lovac zajedno. To je tvoja najjača figura.',
    HowTo.king => 'Ide jedno polje u bilo kojem smjeru, ali nikad na napadnuto polje. Čuvaj ga.',
    HowTo.castling =>
      'Jednom u partiji kralj ide dva polja prema topu, a top ga preskoči i stane s druge strane. '
          'Nijedan se od njih prije toga nije smio micati, između njih ne smije biti ničega, a kralj ne smije biti u šahu, '
          'proći kroz šah ni završiti u šahu.',
    HowTo.enPassant =>
      'Kad protivnički pješak krene dva polja i stane odmah do tvog, smiješ ga uzeti kao da je prešao samo jedno. '
          'To možeš samo odmah, u sljedećem potezu.',
    HowTo.draws =>
      'Nitko ne pobjeđuje kad igrač nije u šahu, a nema mogućeg poteza (pat, prikazan ovdje), kad ostane premalo '
          'figura, kad se ista pozicija pojavi treći put ili nakon pedeset poteza bez uzimanja i bez poteza pješakom.',
  };

  // ---- about ----

  @override
  String get about => 'O aplikaciji';
  @override
  String get aboutLicence =>
      '$appName je slobodan program otvorenog koda pod licencom GNU General Public License, verzija 3. '
      'Njegov kod smiješ koristiti, proučavati, dijeliti i mijenjati. Dolazi bez ikakvog jamstva. '
      'Ime, logotip i likovna djela nisu dio te licence. '
      'Likovna djela smiješ dijeliti dalje samo nepromijenjena i zajedno s aplikacijom.';
  @override
  String get sourceCode => 'Izvorni kod';
  @override
  String get enginesTitle => 'Šahovski programi';
  @override
  String get aboutEngines =>
      'Stockfish i Fairy-Stockfish, autori: razvojni tim Stockfisha i Fabian Fichter (GPL 3).\n'
      'Leela Chess Zero, autori: LCZero (GPL 3).\n'
      'Maia, neuronska mreža koja igra kao ljudi, projekt Maia Chess (GPL 3).';
  @override
  String get rulesTitle => 'Pravila i formule';
  @override
  String get aboutRules =>
      'Šahovska pravila: dartchess, iz projekta Lichess (GPL 3). '
      'Preciznost se u analizi računa prema metodi koju je objavio Lichess.';
  @override
  String get aboutPuzzles => 'Odabrani iz slobodne zbirke zadataka na lichess.org (CC0).';
  @override
  String get privacyTitle => 'Privatnost';
  @override
  String get aboutPrivacy =>
      'Partije s računalom, zadaci, lekcije, analize i postavke ostaju na ovom telefonu. '
      'Partije s prijateljima idu preko našeg poslužitelja u Njemačkoj, koji čuva ime i sliku koje odabereš, '
      'nasumični broj igrača i poteze. Završene partije s prijateljima ondje se brišu nakon 30 dana. '
      'Ako tvoj telefon radi sigurnosne kopije, u njima su tvoje partije, analize i napredak u zadacima i lekcijama.';
  @override
  String get allLicences => 'Sve licence';

  // ---- friend games: the player ----

  @override
  String get chooseYourPlayer => 'Odaberi svog igrača';
  @override
  String get yourPlayer => 'Tvoj igrač';
  @override
  String get howFriendSeesYou => 'Ovako te vidi prijatelj. Registracija nije potrebna.';
  @override
  String get howFriendSeesYouInvited =>
      'Prijatelj te poziva na partiju. Prvo odaberi kako će te vidjeti. Registracija nije potrebna.';
  @override
  String get playerGone => 'Tvoj online igrač više ne postoji. Nastavi i napravi novog.';
  @override
  String get nameTitle => 'Ime';
  @override
  String get otherNames => 'Druga imena';
  @override
  String get pictureTitle => 'Slika';
  @override
  String avatar(String name) => switch (name) {
    'fox' => 'lisica',
    'owl' => 'sova',
    'otter' => 'vidra',
    'bear' => 'medvjed',
    'hare' => 'zec',
    'wolf' => 'vuk',
    'heron' => 'čaplja',
    'badger' => 'jazavac',
    'lynx' => 'ris',
    'seal' => 'tuljan',
    'crane' => 'ždral',
    'stag' => 'jelen',
    'turtle' => 'kornjača',
    'raven' => 'gavran',
    'moth' => 'noćni leptir',
    'koi' => 'koi šaran',
    _ => name,
  };
  @override
  String get save => 'Spremi';
  @override
  String get next => 'Dalje';
  @override
  String get serverKeeps =>
      'Tvoj igrač i partije s prijateljima čuvaju se na našem poslužitelju u Njemačkoj. Prijatelj vidi i imaš li vezu. '
      'Igrač koji se ne koristi 12 mjeseci briše se.';
  @override
  String get yourDataTitle => 'Tvoji podaci';
  @override
  String get deletionCodeAbout =>
      'Ovim kodom možeš izbrisati svoje online podatke preko weba, čak i bez ovog telefona. '
      'Čuvaj ga na sigurnom mjestu i ne daj ga nikome.';
  @override
  String get deleteOnlineData => 'Izbriši moje online podatke';
  @override
  String get deleteOnlineDataQuestion => 'Izbrisati tvoje online podatke?';
  @override
  String deleteOnlineDataAbout({required bool openGame}) =>
      'Tvoj se online igrač briše s poslužitelja, a tvoje ime i slika uklanjaju se iz partija s prijateljima koje su '
      'ondje. Prijatelj još do 30 dana može vidjeti poteze, a završene partije ostaju i na telefonu prijatelja. '
      'Partije na ovom telefonu ostaju. '
      '${!openGame ? '' : 'Partija s prijateljem koja još traje bit će izgubljena. Ako je želiš zadržati, prvo otvori svoju zadnju partiju. '}'
      'Ovo se ne može poništiti.';
  @override
  String get playerNotOpened =>
      'Ovaj telefon nije mogao otvoriti tvog spremljenog igrača. '
      'Ako se to ponavlja, počni s novim. Partije na ovom telefonu ostaju.';
  @override
  String oldPlayerDeleted(String page) =>
      'Stari igrač na poslužitelju briše se sam nakon 12 mjeseci bez partija s prijateljima. '
      'S njegovim kodom za brisanje možeš ga izbrisati odmah na web-stranici $page.';
  @override
  String get startWithNewPlayer => 'Počni s novim igračem';
  @override
  String get wentWrongHere => 'Na ovom telefonu nešto nije uspjelo. Pokušaj ponovno.';

  @override
  String onlineError(OnlineError error) => switch (error) {
    OnlineError.badRequest ||
    OnlineError.tooLarge => 'Nešto u ovom zahtjevu nije u redu. Ažuriraj aplikaciju i pokušaj ponovno.',
    OnlineError.unauthorized => 'Tvoj online igrač više ne postoji. Novog možeš napraviti kad god želiš.',
    OnlineError.notFound => 'Ova partija ili pozivnica više ne postoji. Pozivnice vrijede 24 sata.',
    OnlineError.ownInvite => 'Ovo je tvoja pozivnica. Za igru je pošalji prijatelju.',
    OnlineError.inviteUsed => 'Ova je pozivnica već iskorištena. Zamoli prijatelja za novu.',
    OnlineError.alreadyStarted => 'Partija je već počela. Umjesto toga možeš je predati.',
    OnlineError.rateLimited => 'To je bilo previše odjednom. Pričekaj minutu.',
    OnlineError.unavailable => 'Poslužitelj ne odgovara. Pokušaj ponovno za koji trenutak.',
    OnlineError.offline => 'Trenutačno nema veze.',
    OnlineError.replaced => 'Ova je partija otvorena na drugom zaslonu.',
    OnlineError.closed => 'Partija je zatvorena.',
    OnlineError.gameOver => 'Partija je već gotova.',
    OnlineError.notStarted => 'Partija još nije počela.',
    OnlineError.stale => 'Partija je u međuvremenu otišla dalje.',
    OnlineError.outOfOrder => 'Partija još nije stigla dotle.',
    OnlineError.notYourTurn => 'Na potezu je tvoj prijatelj.',
    OnlineError.illegalMove => 'Taj potez ovdje nije dopušten.',
    OnlineError.noOffer => 'Više nema ponude na koju bi se odgovorilo.',
    OnlineError.offerTooSoon => 'Remi možeš opet ponuditi nakon svog sljedećeg poteza.',
    OnlineError.noClaim => 'To se sada ne može zatražiti.',
    OnlineError.notFinished => 'Partija još traje.',
    OnlineError.opponentGone => 'Tvoj prijatelj više ne igra online.',
  };

  // ---- friend games: the invite ----

  @override
  String get change => 'Promijeni';
  @override
  String get openGameTitle => 'Tvoja otvorena partija';
  @override
  String get continueGame => 'Nastavi';
  @override
  String get inviteFriendTitle => 'Pozovi prijatelja';
  @override
  String get sendInviteLink => 'Pošalji pozivnicu';
  @override
  String get howInvitesWork =>
      'Odaberi WhatsApp ili neku drugu aplikaciju, a onda se vrati ovamo. Partija počinje kad oboje budete u aplikaciji.';
  @override
  String get invitedTitle => 'Prijatelj te poziva?';
  @override
  String get tapLinkInMessage => 'Dodirni poveznicu u prijateljevoj poruci.';
  @override
  String get haveCode => 'Imam kod';
  @override
  String get inviteCode => 'Kod pozivnice';
  @override
  String get join => 'Pridruži se';
  @override
  String get codeNotComplete => 'Kod pozivnice ima 8 znakova: slova i brojke.';
  @override
  String inviteByLink(Uri link) => 'Igraj šah sa mnom u aplikaciji $appName. Dodirni poveznicu i počinjemo:\n$link';
  @override
  String inviteByCode(String code) => 'Igraj šah sa mnom. Upiši ovaj kod u aplikaciju $appName: $code';
  @override
  String get waitingForFriend => 'Čekamo prijatelja';
  @override
  String get howToSendLink =>
      'Pošalji poveznicu jednom prijatelju i vrati se ovamo. Partija počinje čim je prijatelj dodirne i oboje budete '
      'u aplikaciji. Poveznica vrijedi 24 sata.';
  @override
  String get sendLink => 'Pošalji poveznicu';
  @override
  String get copyLink => 'Kopiraj poveznicu';
  @override
  String get copied => 'Kopirano';
  @override
  String linkFails(String code) => 'Ako poveznica ne otvori aplikaciju, prijatelj može upisati ovaj kod: $code';
  @override
  String linkFailsSpoken(String code) => 'Ako poveznica ne otvori aplikaciju, prijatelj može upisati kod $code';
  @override
  String get cancelInvite => 'Otkaži pozivnicu';
  @override
  String get friendsInvite => 'Poziv od prijatelja';
  @override
  String wantsToPlay(String? friend) => '${_friend(friend)} želi igrati šah s tobom';
  @override
  String youPlay(Side side) => side == Side.white ? 'Igraš bijelim figurama' : 'Igraš crnim figurama';
  @override
  String clockEach({required int minutes, required int seconds}) =>
      '${clock(minutes: minutes, seconds: seconds)} po igraču';
  @override
  String get ownInviteCancelled => 'Tvoja se poslana pozivnica tada otkazuje.';
  @override
  String get play => 'Igraj';
  @override
  String get friendInOtherGame => 'Prijatelj te već čeka u drugoj partiji. Prvo odigraj tu partiju.';
  @override
  String get inviteGoneOtherGame => 'Ova pozivnica više ne postoji. Ali imaš drugu otvorenu partiju s prijateljem.';
  @override
  String get goToOtherGame => 'Idi u drugu partiju';
  @override
  String get alreadyPlayed => 'Ova je partija već odigrana.';

  // ---- friend games: the game ----

  @override
  String get connecting => 'Povezivanje';
  @override
  String get noAnswerYet => 'Još nema odgovora. Provjeri internetsku vezu.';
  @override
  String get noConnectionTrying => 'Trenutačno nema veze. Pokušavamo ponovno.';
  @override
  String get reconnecting => 'Ponovno povezivanje';
  @override
  String get playHere => 'Igraj ovdje';
  @override
  String get almostReady => 'Još samo malo';
  @override
  String friendNotHere(String? friend) =>
      '${_friend(friend)} trenutačno nije u aplikaciji. Partija počinje čim oboje budete ovdje.';
  @override
  String get writeToFriend =>
      'Aplikacija ne šalje poruke. Napiši prijatelju: „Čekam te, otvori $appName.” '
      'Ovu stranicu možeš zatvoriti i vratiti se.';
  @override
  String get leaveGame => 'Napusti partiju';
  @override
  String get notConnected => 'Trenutačno bez veze';

  /// The friend's name stands beside the picture just above, and cannot be bent here.
  @override
  String waitingFor(String? friend, {required Side you}) => '${sideName(you)}, čekaš potez protivnika';
  @override
  String offersDraw(String? friend) => '${_friend(friend)} nudi remi';
  @override
  String get drawOffered => 'Remi je ponuđen';
  @override
  String friendAway(String? friend, {required int seconds}) =>
      '${_friend(friend)} nije tu. Pobjedu možeš zatražiti za $seconds s';
  @override
  String friendAwaySpoken(String? friend) => '${_friend(friend)} nije tu. Pobjedu možeš zatražiti nakon jedne minute.';
  @override
  String friendStillAway(String? friend) => '${_friend(friend)} još nije tu. Sada možeš zatražiti pobjedu';
  @override
  String wantsRematch(String? friend) => '${_friend(friend)} želi revanš';
  @override
  String get rematch => 'Revanš';
  @override
  String get rematchAsked => 'Zatraženo';
  @override
  String get accept => 'Prihvati';
  @override
  String get acceptRematch => 'Prihvati revanš';
  @override
  String get acceptDraw => 'Prihvati remi';
  @override
  String get decline => 'Odbij';
  @override
  String get declineDraw => 'Odbij remi';
  @override
  String get claimWin => 'Uzmi pobjedu';
  @override
  String get claimWinSpoken => 'Zatraži pobjedu';
  @override
  String get no => 'Ne';
}
