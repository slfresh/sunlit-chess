import 'package:dartchess/dartchess.dart';

/// Thinking time for the whole game, plus time added after every move.
class TimeControl {
  const TimeControl({required this.initial, this.increment = Duration.zero});
  final Duration initial, increment;

  @override
  bool operator ==(Object other) => other is TimeControl && other.initial == initial && other.increment == increment;
  @override
  int get hashCode => Object.hash(initial, increment);
  @override
  String toString() => 'TimeControl($initial + $increment)';
}

/// The state of both clocks. It never reads the time itself: every question and change takes `now`.
///
/// Time is used up as soon as nothing is left, so a move at exactly that moment is too late.
class ChessClock {
  const ChessClock({
    required this.white,
    required this.black,
    this.increment = Duration.zero,
    this.running,
    this.startedAt,
  }) : assert(
         (running == null) == (startedAt == null),
         'A running clock needs its start time, a stopped one has none.',
       );

  /// Both sides with full time, not running yet.
  ChessClock.full(TimeControl time) : this(white: time.initial, black: time.initial, increment: time.increment);

  /// What each side had left at [startedAt], or has left while the clock is stopped.
  final Duration white, black;
  final Duration increment;

  /// The side whose time is running, or null while stopped.
  final Side? running;

  /// When [running] started thinking, in UTC.
  final DateTime? startedAt;

  Duration remaining(Side side, DateTime now) {
    final left = side == Side.white ? white : black;
    if (side != running) return left;
    final used = now.difference(startedAt!);
    if (used.isNegative) return left; // the phone's own clock was set back
    return used >= left ? Duration.zero : left - used;
  }

  /// Whether the running side has nothing left. Always false while stopped.
  bool isTimeUp(DateTime now) => running != null && remaining(running!, now) == Duration.zero;

  /// [mover] has moved: takes off the time used, adds the increment and starts the other side.
  ///
  /// A move made while the clock is stopped costs no time. Throws [StateError] if the move came too late.
  ChessClock afterMove(Side mover, DateTime now) {
    if (running == mover.opposite) throw StateError('The other side\'s clock is running.');
    if (isTimeUp(now)) throw StateError('The time is used up, so the move does not count.');
    return _with(mover, remaining(mover, now) + increment).start(mover.opposite, now);
  }

  /// Starts or resumes [side]. Does nothing if that side is running already.
  ChessClock start(Side side, DateTime now) {
    if (running == side) return this;
    if (running != null) throw StateError('The other side\'s clock is running.');
    return ChessClock(white: white, black: black, increment: increment, running: side, startedAt: now.toUtc());
  }

  /// Takes off the time used so far and stops.
  ChessClock pause(DateTime now) => running == null ? this : _with(running!, remaining(running!, now));

  /// Stops without taking anything off, for a game that ended at an unknown time.
  ChessClock stop() => ChessClock(white: white, black: black, increment: increment);

  /// [side] ran out of time: nothing left, no increment, stopped.
  ChessClock flag(Side side) => _with(side, Duration.zero);

  /// A stopped clock with a new time for [side].
  ChessClock _with(Side side, Duration left) => ChessClock(
    white: side == Side.white ? left : white,
    black: side == Side.black ? left : black,
    increment: increment,
  );

  @override
  bool operator ==(Object other) =>
      other is ChessClock &&
      other.white == white &&
      other.black == black &&
      other.increment == increment &&
      other.running == running &&
      other.startedAt == startedAt;
  @override
  int get hashCode => Object.hash(white, black, increment, running, startedAt);
  @override
  String toString() => 'ChessClock(white: $white, black: $black, running: ${running?.name}, startedAt: $startedAt)';
}
