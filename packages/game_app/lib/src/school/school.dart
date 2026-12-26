/// The chess school: chapters of short lessons, read from assets/school. The format is described in docs/SCHOOL.md.
///
/// No Flutter here, so that tool/check_school.dart can read the same files. Reading is strict: a wrong move, a missing
/// text or an unknown word in a file throws, and a test reads every file.
library;

import 'package:dartchess/dartchess.dart';

const schoolLanguages = ['en', 'de', 'hr', 'sr'];

/// One text in every language. Moves stand in it as {Nf3} and are shown with the letters of the language.
class LocalText {
  const LocalText(this.by);
  final Map<String, String> by;
  String of(String language) => by[language] ?? by['en']!;

  static final move = RegExp(r'\{([^{}]*)\}');
}

typedef LessonArrow = ({Square from, Square to, bool threat});

class Chapter {
  const Chapter({required this.id, required this.title, required this.about, required this.lessons});
  final String id;
  final LocalText title, about;
  final List<Lesson> lessons;

  static Chapter read(Map<String, Object?> json) {
    final j = _Reader(json, 'chapter');
    final id = j.name('id');
    final chapter = Chapter(
      id: id,
      title: j.text('title'),
      about: j.text('about'),
      lessons: [for (final (i, l) in j.list('lessons').indexed) Lesson._read(_Reader(l, '$id, lesson ${i + 1}'), id)],
    );
    j.done();
    return chapter;
  }
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.about,
    required this.side,
    required this.steps,
    this.puzzles,
  });

  /// Chapter and lesson, such as 'tactics/fork'. The player's progress is kept under it, so it never changes.
  final String id;
  final LocalText title, about;

  /// At the bottom of the board.
  final Side side;
  final List<Step> steps;

  /// The name of the PuzzleTheme with more of the same, offered at the end.
  final String? puzzles;

  static Lesson _read(_Reader j, String chapter) {
    final id = '$chapter/${j.name('id')}';
    j.where = id;
    final side = switch (j.maybe<String>('side')) {
      null || 'white' => Side.white,
      'black' => Side.black,
      final s => throw FormatException('$id: side $s'),
    };
    final steps = <Step>[];
    Position? now;
    for (final (i, s) in j.list('steps').indexed) {
      final step = Step._read(_Reader(s, '$id, step ${i + 1}'), now, side);
      now = step.end;
      steps.add(step);
    }
    if (steps.isEmpty) throw FormatException('$id: no steps');
    final lesson = Lesson(
      id: id,
      title: j.text('title'),
      about: j.text('about'),
      side: side,
      steps: steps,
      puzzles: j.maybe('puzzles'),
    );
    j.done();
    return lesson;
  }
}

sealed class Step {
  const Step({required this.start, required this.text, required this.arrows, required this.mark, required this.piece});

  final Position start;
  final LocalText text;
  final List<LessonArrow> arrows;

  /// A square to look at.
  final Square? mark;

  /// The piece whose moves are shown.
  final Square? piece;

  /// Where the next step begins, unless it has a position of its own.
  Position? get end;

  static Step _read(_Reader j, Position? before, Side side) {
    final type = j.name('type'), fen = j.maybe<String>('fen');
    final Position start;
    if (fen == null) {
      if (before == null) throw FormatException('${j.where}: needs a fen');
      start = before;
    } else {
      final setup = Setup.parseFen(fen);
      start = type == 'collect'
          // Kings would only be in the way of the first lessons, and no real position is without them.
          ? Chess(board: setup.board, turn: setup.turn, castles: Castles.empty, halfmoves: 0, fullmoves: 1)
          : Chess.fromSetup(setup);
    }
    final text = j.text('text'), arrows = [for (final a in j.strings('arrows')) _arrow(a, j.where)];
    final mark = j.square('mark'), piece = j.square('piece');
    final Step step;
    switch (type) {
      case 'show':
        step = ShowStep(start: start, text: text, arrows: arrows, mark: mark, piece: piece);
      case 'play':
        step = PlayStep(
          start: start,
          text: text,
          arrows: arrows,
          mark: mark,
          moves: _line(start, j.strings('moves'), j.where),
        );
      case 'find':
        final written = j.strings('answer');
        if (written.isEmpty || written.length.isEven) {
          throw FormatException('${j.where}: answer must end with your move');
        }
        final last = written.last.split('|');
        final line = _line(start, [...written.take(written.length - 1), last.first], j.where);
        final before = line.take(line.length - 1).fold(start, (p, m) => p.play(m));
        step = FindStep(
          start: start,
          text: text,
          arrows: arrows,
          mark: mark,
          line: line,
          also: [for (final m in last.skip(1)) _move(before, m, j.where)],
          wrong: {for (final MapEntry(:key, :value) in j.texts('wrong').entries) _move(start, key, j.where): value},
          hint: j.text('hint'),
          right: j.text('right'),
        );
        if (start.turn != side) throw FormatException('${j.where}: the other side is to move');
      case 'choose':
        final options = [
          for (final (i, o) in j.list('options').indexed)
            MoveOption._read(_Reader(o, '${j.where}, option ${i + 1}'), start),
        ];
        if (options.length < 2 || options.length > 3 || options.where((o) => o.good).length != 1) {
          throw FormatException('${j.where}: two or three options, one of them good');
        }
        if (start.turn != side) throw FormatException('${j.where}: the other side is to move');
        step = ChooseStep(start: start, text: text, arrows: arrows, mark: mark, options: options);
      case 'ask':
        final answers = [
          for (final (i, a) in j.list('answers').indexed) Answer._read(_Reader(a, '${j.where}, answer ${i + 1}')),
        ];
        if (answers.length < 2 || answers.length > 4 || answers.where((a) => a.good).length != 1) {
          throw FormatException('${j.where}: two to four answers, one of them good');
        }
        step = AskStep(start: start, text: text, arrows: arrows, mark: mark, answers: answers);
      case 'collect':
        if (piece == null || start.board.pieceAt(piece)?.color != side || start.turn != side) {
          throw FormatException('${j.where}: collect needs a piece of yours');
        }
        step = CollectStep(start: start, text: text, piece: piece, moves: j.get<int>('moves'), right: j.text('right'));
      default:
        throw FormatException('${j.where}: unknown type $type');
    }
    j.done();
    return step;
  }

  static NormalMove _move(Position p, String san, String where) {
    final m = p.parseSan(san);
    if (m is! NormalMove) throw FormatException('$where: $san is not possible in ${p.fen}');
    final exact = p.makeSan(m).$2;
    if (exact != san) throw FormatException('$where: write $exact, not $san');
    return m;
  }

  static List<NormalMove> _line(Position start, List<String> sans, String where) {
    var p = start;
    final line = <NormalMove>[];
    for (final san in sans) {
      final m = _move(p, san, where);
      line.add(m);
      p = p.play(m);
    }
    return line;
  }

  static LessonArrow _arrow(String s, String where) {
    final m = RegExp(r'^([a-h][1-8])([a-h][1-8])(\?)?$').firstMatch(s);
    if (m == null) throw FormatException('$where: arrow $s');
    return (from: Square.fromName(m[1]!), to: Square.fromName(m[2]!), threat: m[3] != null);
  }
}

/// Something to read, with a position.
class ShowStep extends Step {
  const ShowStep({required super.start, required super.text, required super.arrows, super.mark, super.piece});
  @override
  Position get end => start;
}

/// The board plays [moves] by itself; the text is about them.
class PlayStep extends Step {
  const PlayStep({required super.start, required super.text, required super.arrows, required this.moves, super.mark})
    : super(piece: null);
  final List<NormalMove> moves;
  @override
  Position get end => moves.fold(start, (p, m) => p.play(m));
}

/// The player finds every second move of [line], beginning with the first. Any other checkmate is right as well.
class FindStep extends Step {
  const FindStep({
    required super.start,
    required super.text,
    required super.arrows,
    required this.line,
    required this.also,
    required this.wrong,
    required this.hint,
    required this.right,
    super.mark,
  }) : super(piece: null);
  final List<NormalMove> line;

  /// Just as good in place of the last move.
  final List<NormalMove> also;

  /// What to say to some wrong first moves.
  final Map<NormalMove, LocalText> wrong;
  final LocalText hint, right;
  @override
  Position get end => line.fold(start, (p, m) => p.play(m));
}

class MoveOption {
  const MoveOption({required this.move, required this.good, required this.text, required this.reply});
  final NormalMove move;
  final bool good;

  /// Why it is good or not.
  final LocalText text;

  /// What happens then, played on the board.
  final List<NormalMove> reply;

  static MoveOption _read(_Reader j, Position start) {
    final move = Step._move(start, j.get('move'), j.where);
    final option = MoveOption(
      move: move,
      good: j.maybe<bool>('good') ?? false,
      text: j.text('text'),
      reply: Step._line(start.play(move), j.strings('reply'), j.where),
    );
    j.done();
    return option;
  }
}

/// Which move is better?
class ChooseStep extends Step {
  const ChooseStep({
    required super.start,
    required super.text,
    required super.arrows,
    required this.options,
    super.mark,
  }) : super(piece: null);
  final List<MoveOption> options;
  @override
  Position get end {
    final good = options.firstWhere((o) => o.good);
    return [good.move, ...good.reply].fold(start, (p, m) => p.play(m));
  }
}

class Answer {
  const Answer({required this.words, required this.good, required this.text});
  final LocalText words;
  final bool good;
  final LocalText text;

  static Answer _read(_Reader j) {
    final a = Answer(words: j.text('words'), good: j.maybe<bool>('good') ?? false, text: j.text('text'));
    j.done();
    return a;
  }
}

/// A question about the position, answered in words.
class AskStep extends Step {
  const AskStep({required super.start, required super.text, required super.arrows, required this.answers, super.mark})
    : super(piece: null);
  final List<Answer> answers;
  @override
  Position get end => start;
}

/// One piece takes everything there is, while the other side stands still. For learning how the pieces move.
class CollectStep extends Step {
  const CollectStep({
    required super.start,
    required super.text,
    required Square super.piece,
    required this.moves,
    required this.right,
  }) : super(arrows: const [], mark: null);

  /// The fewest moves in which it can be done.
  final int moves;
  final LocalText right;

  /// There is no real position to go on from.
  @override
  Position? get end => null;

  /// Where the piece on [from] can go on [board].
  static SquareSet reach(Board board, Square from) {
    final piece = board.pieceAt(from)!, own = board.bySide(piece.color);
    if (piece.role != Role.pawn) {
      final all = attacks(piece, from, board.occupied).diff(own);
      return piece.role == Role.king ? SquareSet.fromSquares(all.squares.where((s) => !guarded(board, from, s))) : all;
    }
    var set = pawnAttacks(piece.color, from).intersect(board.bySide(piece.color.opposite));
    final step = piece.color == Side.white ? 8 : -8, first = from.rank == (piece.color == Side.white ? 1 : 6);
    for (var i = 1, to = from + step; i <= (first ? 2 : 1) && to >= 0 && to < 64; i++, to += step) {
      if (board.occupied.has(Square(to))) break;
      set = set.withSquare(Square(to));
    }
    return set;
  }

  /// Whether the piece from [from] could be taken on [to].
  static bool guarded(Board board, Square from, Square to) {
    final piece = board.pieceAt(from)!, after = board.removePieceAt(from).setPieceAt(to, piece);
    return after.attacksTo(to, piece.color.opposite).isNotEmpty;
  }
}

/// Reads one JSON object and notices what nobody asked for, such as a misspelt word.
class _Reader {
  _Reader(Object? json, this.where)
    : _json = json is Map<String, Object?> ? json : throw FormatException('$where: $json');
  final Map<String, Object?> _json;
  final _used = <String>{};
  String where;

  T? maybe<T>(String key) {
    _used.add(key);
    final v = _json[key];
    if (v is! T?) throw FormatException('$where: $key is $v');
    return v;
  }

  T get<T extends Object>(String key) => maybe<T>(key) ?? (throw FormatException('$where: $key is missing'));

  String name(String key) {
    final n = get<String>(key);
    if (!RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(n)) throw FormatException('$where: $key $n');
    return n;
  }

  Square? square(String key) {
    final s = maybe<String>(key);
    return s == null ? null : Square.parse(s) ?? (throw FormatException('$where: $key $s'));
  }

  List<Object?> list(String key) => get<List<Object?>>(key);
  List<String> strings(String key) => (maybe<List<Object?>>(key) ?? const []).cast<String>().toList();
  LocalText text(String key) => _text(get<Object>(key), key);
  Map<String, LocalText> texts(String key) => {
    for (final MapEntry(key: k, :value) in (maybe<Map<String, Object?>>(key) ?? const {}).entries)
      k: _text(value!, '$key $k'),
  };

  LocalText _text(Object value, String key) {
    if (value is! Map<String, Object?> || value['en'] is! String) {
      throw FormatException('$where: $key needs a text in en');
    }
    for (final MapEntry(key: language, value: words) in value.entries) {
      if (!schoolLanguages.contains(language) || words is! String || words.trim() != words || words.isEmpty) {
        throw FormatException('$where: $key in $language');
      }
    }
    return LocalText(value.cast<String, String>());
  }

  void done() {
    final left = _json.keys.toSet().difference(_used);
    if (left.isNotEmpty) throw FormatException('$where: unknown ${left.join(', ')}');
  }
}
