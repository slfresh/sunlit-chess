// Checks the lessons in assets/school, first by the rules and then with Stockfish.
//   dart run tool/check_school.dart [chapter ...] [--no-engine] [--depth=18] [--all]
// PROBLEM lines must be settled. NOTE lines are for a person to judge. --all also prints the engine's opinion of every
// position, to compare with what the texts say. The engine is any UCI program; its command stands in CHESS_ENGINE.
// Without it, Stockfish is started in WSL from ~/sunlit-engine/stockfish.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:game_app/src/school/school.dart';

late Engine engine;
int problems = 0, depth = 18;
bool all = false;

void problem(String where, String what) {
  problems++;
  print('PROBLEM $where: $what');
}

void note(String where, String what) => print('NOTE $where: $what');

Future<void> main(List<String> args) async {
  all = args.contains('--all');
  for (final a in args.where((a) => a.startsWith('--depth='))) {
    depth = int.parse(a.split('=').last);
  }
  var names = args.where((a) => !a.startsWith('--')).toList();
  if (names.isEmpty) {
    names = [for (final f in Directory('assets/school').listSync()) f.uri.pathSegments.last.replaceAll('.json', '')];
  }
  final chapters = <Chapter>[];
  for (final name in names) {
    try {
      final c = Chapter.read(jsonDecode(File('assets/school/$name.json').readAsStringSync()) as Map<String, Object?>);
      if (c.id != name) problem(name, 'the id is ${c.id}');
      chapters.add(c);
      for (final l in c.lessons) {
        l.steps.asMap().forEach((i, s) => checkRules('${l.id}, step ${i + 1}', s));
      }
    } on FormatException catch (e) {
      problem(name, e.message);
    }
  }
  if (!args.contains('--no-engine')) {
    engine = await Engine.start();
    for (final c in chapters) {
      for (final l in c.lessons) {
        for (final (i, s) in l.steps.indexed) {
          await checkMoves('${l.id}, step ${i + 1}', s);
        }
      }
    }
    engine.quit();
  }
  print('${chapters.fold(0, (n, c) => n + c.lessons.length)} lessons, $problems problems');
  exitCode = problems == 0 ? 0 : 1;
}

void checkRules(String where, Step s) {
  if (s case CollectStep(:final start, :final piece, :final moves)) {
    final fewest = fewestMoves(start.board, piece!);
    if (fewest != moves) problem(where, 'it takes $fewest moves, not $moves');
  }
}

/// How many moves it takes to capture everything without ever standing where the piece could be taken.
int? fewestMoves(Board start, Square from) {
  final enemy = start.pieceAt(from)!.color.opposite;
  var now = [(start, from)];
  final seen = {(start.fen, from)};
  for (var n = 0; n < 16; n++) {
    if (now.any((s) => s.$1.bySide(enemy).isEmpty)) return n;
    final next = <(Board, Square)>[];
    for (final (board, at) in now) {
      for (final to in CollectStep.reach(board, at).squares) {
        if (CollectStep.guarded(board, at, to)) continue;
        final b = board.removePieceAt(at).setPieceAt(to, board.pieceAt(at)!);
        if (seen.add((b.fen, to))) next.add((b, to));
      }
    }
    now = next;
  }
  return null;
}

Future<void> checkMoves(String where, Step s) async {
  if (s is CollectStep) return;
  if (all) await say(where, s.start);
  switch (s) {
    case FindStep(:final start, :final line, :final also, :final wrong):
      var p = start;
      for (final (i, m) in line.indexed) {
        final lines = await engine.think(p), best = lines.first, san = p.makeSan(m).$2;
        final own = lines.where((l) => l.move == m.uci || same(p, l.move, m)).firstOrNull ?? await engine.look(p, m);
        final behind = best.score - own.score;
        if (i.isEven) {
          final last = i == line.length - 1,
              fine = {
                m.uci,
                if (last)
                  for (final a in also) a.uci,
              };
          if (behind > 40 && !(p.play(m).isCheckmate)) {
            problem(where, '$san (${own.words}) is not best; ${sanOf(p, best.move)} is ${best.words}');
          }
          for (final l in lines) {
            final other = NormalMove.fromUci(l.move);
            if (fine.any((f) => same(p, l.move, NormalMove.fromUci(f)))) continue;
            // Every checkmate is accepted by the app.
            if (own.score - l.score < 90 && !p.play(other).isCheckmate) {
              problem(where, 'beside $san (${own.words}), ${sanOf(p, l.move)} (${l.words}) is good as well');
            }
          }
        } else if (behind > 150) {
          note(where, 'the answer $san (${own.words}) is weak; ${sanOf(p, best.move)} is ${best.words}');
        }
        if (i == 0) {
          for (final w in wrong.keys) {
            final l = await engine.look(p, w);
            if (own.score - l.score < 60) problem(where, '${p.makeSan(w).$2} (${l.words}) is called wrong but is good');
            if (same(p, w.uci, m)) problem(where, '${p.makeSan(w).$2} is both right and wrong');
          }
        }
        p = p.play(m);
      }
      print('  $where: ends ${await words(p)}');
    case ChooseStep(:final start, :final options):
      final good = options.firstWhere((o) => o.good), g = await engine.look(start, good.move);
      final best = (await engine.think(start)).first;
      // In a won position two searches of the same move can differ by several pawns.
      if (!same(start, best.move, good.move) && calm(best.score) - calm(g.score) > 60) {
        problem(
          where,
          '${sanOf(start, good.move.uci)} (${g.words}) is called good; ${sanOf(start, best.move)} is ${best.words}',
        );
      }
      for (final o in options) {
        final own = await engine.look(start, o.move);
        print('  $where: ${sanOf(start, o.move.uci)} ${own.words}${o.good ? ', the good one' : ''}');
        if (!o.good && g.score - own.score < 60) {
          problem(
            where,
            '${sanOf(start, o.move.uci)} (${own.words}) is hardly worse than ${sanOf(start, good.move.uci)}',
          );
        }
        var p = start.play(o.move);
        for (final r in o.reply) {
          final b = (await engine.think(p)).first, now = await engine.look(p, r);
          if (b.score - now.score > 80) {
            note(
              where,
              'after ${sanOf(start, o.move.uci)} the reply ${sanOf(p, r.uci)} (${now.words}) is not best; '
              '${sanOf(p, b.move)} is ${b.words}',
            );
          }
          p = p.play(r);
        }
      }
    case PlayStep(:final end) when all:
      await say('$where, after the moves', end);
    default:
  }
}

/// Beyond six pawns a position is simply won, and more points hardly mean anything.
int calm(int score) => switch (score.abs()) {
  <= 600 => score,
  > 50000 => score.sign * 700, // Mate, sooner or later.
  final s => score.sign * (600 + (s - 600) ~/ 40),
};

bool same(Position p, String uci, NormalMove m) => p.makeSan(NormalMove.fromUci(uci)).$2 == p.makeSan(m).$2;
String sanOf(Position p, String uci) => p.makeSan(NormalMove.fromUci(uci)).$2;

Future<void> say(String where, Position p) async => print('  $where: ${await words(p)}   ${p.fen}');

Future<String> words(Position p) async {
  if (p.isCheckmate) return 'checkmate';
  if (p.isStalemate) return 'stalemate';
  final l = (await engine.think(p)).first;
  return '${p.turn.name} to move ${l.words}, best ${sanOf(p, l.move)}';
}

/// One line of the engine. [score] is for the side to move, in centipawns; a mate counts as very much.
class Line {
  Line(this.move, this.score, this.words);
  final String move, words;
  final int score;
}

class Engine {
  Engine._(this._p) {
    _p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(_lines.add);
    _p.stderr.drain<void>().ignore();
  }
  final Process _p;
  final _lines = StreamController<String>.broadcast();
  final _known = <String, List<Line>>{};

  static Future<Engine> start() async {
    final own = Platform.environment['CHESS_ENGINE'];
    final e = Engine._(
      own != null
          ? await Process.start(own, const [])
          : await Process.start('wsl', ['-d', 'Ubuntu', '--', 'bash', '-c', '~/sunlit-engine/stockfish']),
    );
    e._send('uci');
    await e._until('uciok');
    e
      .._send('setoption name Hash value 128')
      .._send('setoption name Threads value 2');
    return e;
  }

  void _send(String s) => _p.stdin.writeln(s);
  Future<List<String>> _until(String word) async {
    final got = <String>[];
    await for (final l in _lines.stream.timeout(const Duration(minutes: 3))) {
      got.add(l);
      if (l.startsWith(word)) return got;
    }
    throw StateError('the engine has gone');
  }

  /// The four best moves, best first.
  Future<List<Line>> think(Position p) => _ask(p, 4, null);

  /// What [m] is worth, for the side that plays it.
  Future<Line> look(Position p, NormalMove m) async => (await _ask(p, 1, p.normalizeMove(m).uci)).first;

  Future<List<Line>> _ask(Position p, int lines, String? only) async {
    final key = '${p.fen} $lines $only';
    if (_known[key] case final k?) return k;
    final castled = only != null && p is Chess ? _standard(p, only) : only;
    _send('setoption name MultiPV value $lines');
    _send('position fen ${p.fen}');
    final answer = _until('bestmove');
    _send('go depth $depth${castled == null ? '' : ' searchmoves $castled'}');
    final found = <int, Line>{};
    for (final l in await answer) {
      final m = RegExp(
        r'^info depth \d+ .*?multipv (\d+) score (cp|mate) (-?\d+) (?!lowerbound|upperbound).*? pv (\S+)',
      ).firstMatch(l);
      if (m == null) continue;
      final n = int.parse(m[3]!), mate = m[2] == 'mate';
      found[int.parse(m[1]!)] = Line(
        m[4]!,
        !mate ? n : (n > 0 ? 100000 - n * 100 : -100000 - n * 100),
        mate ? 'mate in $n' : '${n >= 0 ? '+' : ''}${(n / 100).toStringAsFixed(1)}',
      );
    }
    if (found.isEmpty) throw StateError('no answer for ${p.fen} $only');
    return _known[key] = [for (var i = 1; i <= found.length; i++) found[i]!];
  }

  /// Stockfish writes castling as the king's own two steps.
  static String _standard(Position p, String uci) {
    final m = NormalMove.fromUci(uci);
    if (p.board.roleAt(m.from) != Role.king || !p.board.bySide(p.turn).has(m.to)) return uci;
    return '${m.from.name}${kingCastlesTo(p.turn, m.to > m.from ? CastlingSide.king : CastlingSide.queen).name}';
  }

  void quit() {
    _send('quit');
    _p.stdin.close();
  }
}
