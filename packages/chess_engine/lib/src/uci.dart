/// Reading what engines write. Anything unclear is dropped, never guessed.
library;

/// One `info` line that carries a full evaluation, from the side to move.
class InfoLine {
  const InfoLine({required this.depth, required this.multiPv, required this.pv, this.centipawns, this.mateIn});

  final int depth;
  final int multiPv;
  final int? centipawns;
  final int? mateIn;
  final List<String> pv;
}

/// Null for every line that is not a complete, exact evaluation.
InfoLine? parseInfo(String line) {
  final words = line.trim().split(RegExp(r'\s+'));
  if (words.first != 'info' || words.contains('string')) return null;
  if (words.contains('lowerbound') || words.contains('upperbound')) return null;

  int? numberAfter(String name) {
    final at = words.indexOf(name);
    return at < 0 || at + 1 >= words.length ? null : int.tryParse(words[at + 1]);
  }

  final pvAt = words.indexOf('pv');
  final depth = numberAfter('depth');
  final multiPv = words.contains('multipv') ? numberAfter('multipv') : 1;
  if (pvAt < 0 || pvAt + 1 >= words.length || depth == null || depth < 1 || multiPv == null || multiPv < 1) return null;

  final centipawns = numberAfter('cp');
  final mateIn = numberAfter('mate');
  if ((centipawns == null) == (mateIn == null) || mateIn == 0) return null;
  return InfoLine(depth: depth, multiPv: multiPv, centipawns: centipawns, mateIn: mateIn, pv: words.sublist(pvAt + 1));
}

/// Joins MultiPV lines into sets, so that lines of two different moments are never mixed.
class LineCollector {
  LineCollector(this.expected);

  /// How many lines make a full set.
  final int expected;

  List<InfoLine> _batch = [];
  List<InfoLine>? _full;

  /// True when [line] completes a set.
  bool add(InfoLine line) {
    if (line.multiPv == 1) {
      _batch = [line];
    } else if (_batch.isNotEmpty && line.multiPv == _batch.length + 1) {
      _batch.add(line);
    } else {
      _batch = [];
    }
    if (_batch.length != expected) return false;
    _full = _batch;
    _batch = [];
    return true;
  }

  bool get hasFullSet => _full != null;

  /// The last full set, or whatever has come so far.
  List<InfoLine> get lines => _full ?? _batch;
}

final _policy = RegExp(r'^info string ([a-h][1-8][a-h][1-8][qrbn]?)\s+\(.*?\(P:\s*(\d+(?:\.\d+)?)%\)');

/// How likely lc0's network finds a move, in percent, from a line of its `VerboseMoveStats`.
///
/// Castling is always written e1h1 here, unlike in lc0's own `bestmove`.
(String move, double percent)? parsePolicy(String line) {
  final match = _policy.firstMatch(line.trim());
  if (match == null) return null;
  return (match[1]!, double.parse(match[2]!));
}
