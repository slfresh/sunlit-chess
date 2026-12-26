import 'dart:async';

import 'package:board_3d/board_3d.dart';
import 'package:board_api/board_api.dart';
import 'package:flutter/widgets.dart';
import 'package:game_app/game_app.dart';
import 'package:material_ui/material_ui.dart' show CircularProgressIndicator;

/// Opens the 3D board once, when it is first needed, and keeps it for as long as the app runs.
///
/// Some phones freeze instead of failing. So a marker is saved before a scene opens and removed when it has drawn.
/// If the marker is still there at the next start, the app opens with the 2D board. The speed test has its own marker,
/// with the detail to use when the app dies during the test.
class PhoneBoard3D with WidgetsBindingObserver implements Board3DProvider {
  PhoneBoard3D._(this._store, this._settings, this._tries, this._testTries) {
    WidgetsBinding.instance.addObserver(this);
    _settings.addListener(_onSettings);
  }
  final JsonStore _store;
  final SettingsController _settings;
  final _engine = ValueNotifier<Board3DEngine?>(null);
  Future<void>? _opening;

  /// Starts in a row that did not finish.
  int _tries;

  /// Earlier starts in a row that ended in the middle of the speed test.
  final int _testTries;

  /// A scene did not open in time. It counts like a start in which the player left: 2D after the second time in a row.
  bool _hung = false;

  /// How many things are going on during which a phone may freeze.
  int _risks = 0;
  bool get _starting => _risks > 0;

  /// Quality changes run one after another; two at once would leave two suns in the scene.
  Future<void> _work = Future.value();
  Detail? _shown, _next;
  Look _look = Look.window, _nextLook = Look.window;

  /// Boards on screen, and how often that or the app's place on screen changed. A speed only counts undisturbed.
  int _boards = 0, _disturbed = 0;
  bool _measuring = false;

  /// Set while the speed test has its marker: the detail to use if the app dies now.
  Detail? _safe;

  /// The player can move, so the computer is not looking for its move. That would make the phone look slow.
  /// A hint may still be running.
  bool _quiet = false;

  /// This scene has been on screen before.
  Board3DEngine? _seen;

  static const _marker = 'opening_3d', _test = 'testing_3d';

  /// Below this many pictures per second the flat board is nicer.
  static const _tooSlow = 20;

  static Future<PhoneBoard3D> prepare(JsonStore store, SettingsController settings) async {
    final test = await store.read(_test), left = await store.read(_marker);
    var tries = _count(left), testTries = _count(test);
    // Somebody who leaves in the middle does not have a frozen phone, unless it happens every time.
    if (test != null && (test['left'] != true || testTries >= 2)) {
      final safe = Detail.values.asNameMap()[test['detail']] ?? Detail.low;
      debugPrint('BOARD3D did not finish the speed test last time; using ${safe.name}');
      settings.change((s) => s.copyWith(measured: safe));
      await _remove(store, _test);
      testTries = 0;
    }
    if (left != null && (left['left'] != true || tries >= 2)) {
      debugPrint('BOARD3D did not finish starting last time; using 2D');
      settings.change((s) => s.copyWith(board: BoardMode.twoD));
      await _remove(store, _marker);
      tries = 0;
    }
    return PhoneBoard3D._(store, settings, tries, testTries);
  }

  static int _count(Map<String, Object?>? marker) => switch (marker?['tries']) {
    final int n => n,
    _ => marker == null ? 0 : 1,
  };

  @override
  final available = ValueNotifier(true);
  @override
  Set<Look> get looks => Look.values.toSet();

  static BoardLook _scene(Look l) => switch (l) {
    Look.window => BoardLook.window,
    Look.porcelain => BoardLook.porcelain,
    Look.quarry => BoardLook.quarry,
  };

  @override
  Future<bool> setFlat(bool flat) async {
    final e = _engine.value;
    await e?.setFlat(flat);
    return e == null || e.isFlat == flat;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _disturbed++;
    if (state == AppLifecycleState.hidden) {
      if (_starting) unawaited(_write(_marker, {'tries': _tries + 1, 'left': true}));
      if (_safe case final d?) {
        unawaited(_write(_test, {'detail': d.name, 'tries': _testTries + 1, 'left': true}));
      }
    }
    if (state == AppLifecycleState.resumed) unawaited(_measure());
  }

  @override
  void warmUp() {
    if (available.value && _settings.value.board == BoardMode.threeD) _opening ??= _open();
  }

  /// The first real picture of a scene is the other moment at which a phone may freeze.
  Future<void> _firstPicture() async {
    await _marked(() async {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    _tries = 0;
    _onSettings();
  }

  /// Keeps the marker on disk while [work] runs.
  Future<void> _marked(Future<void> Function() work) async {
    if (_risks++ == 0) await _write(_marker, {'tries': _tries + 1});
    try {
      await work();
    } finally {
      if (--_risks == 0) {
        await (_hung ? _write(_marker, {'tries': _tries + 1, 'left': true}) : _remove(_store, _marker));
      }
    }
  }

  // A full phone must not cost the 3D board.
  Future<void> _write(String name, Map<String, Object?> value) =>
      _store.write(name, value).onError((e, _) => debugPrint('BOARD3D marker not written: $e'));
  static Future<void> _remove(JsonStore store, String name) =>
      store.delete(name).onError((e, _) => debugPrint('BOARD3D marker not removed: $e'));

  Future<void> _open() async {
    final watch = Stopwatch()..start();
    await _marked(() async {
      try {
        final known = _wanted(_settings.value) ?? Detail.medium;
        _look = _nextLook = _settings.value.look;
        _engine.value = await Board3DEngine.open(look: _scene(_look), quality: _quality(known));
        _shown = _next = known;
        debugPrint('BOARD3D ready after ${watch.elapsedMilliseconds} ms');
      } on Object catch (e, s) {
        debugPrint('BOARD3D failed: $e\n$s');
        _hung = e is TimeoutException;
        _fail();
      }
    });
    _onSettings();
  }

  void _fail() {
    available.value = false;
    final old = _engine.value;
    _engine.value = null;
    if (old == null) return;
    // Once nothing shows it any more. Otherwise it would go on drawing for nobody.
    _work = _work.then((_) async {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
      await old.close().onError((e, _) => debugPrint('BOARD3D not closed: $e'));
    });
  }

  static bool get _visible =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;

  /// Undisturbed measurements in which nothing at all was drawn.
  int _blank = 0;

  /// How fast medium was. Kept, so that a test interrupted after this need not begin again.
  double? _medium;

  /// Finds out once what this phone can do. Anything that interrupts it only means that it is done another time.
  Future<void> _measure() async {
    final e = _engine.value;
    bool open() =>
        _visible && _quiet && _boards > 0 && _settings.value.detail == Detail.auto && _settings.value.measured == null;
    if (e == null || _starting || _measuring || !open()) return;
    _measuring = true;
    final before = _disturbed;

    // Null when interrupted. [orElse] is what the next start uses if the app dies during this test.
    Future<double?> speed(Detail d, {required Detail orElse}) async {
      _safe = orElse;
      await _write(_test, {'detail': orElse.name, 'tries': _testTries + 1});
      if (d != _shown) {
        await _show(d);
        // The picture gets its new size a moment later.
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final fps = await e.measureSpeed();
      if (before != _disturbed || !open()) {
        debugPrint('BOARD3D speed not used: interrupted');
        return null;
      }
      debugPrint('BOARD3D ${d.name} runs at ${fps.toStringAsFixed(1)} fps');
      return fps;
    }

    try {
      // Right after a move the phone is slower than usual.
      await Future<void>.delayed(const Duration(seconds: 2));
      if (before != _disturbed || !open()) return;
      final medium = _medium ?? await speed(Detail.medium, orElse: Detail.low);
      if (medium == null) return;
      if (medium == 0) {
        debugPrint('BOARD3D drew nothing');
        if (++_blank < 2) return;
        _settings.change((s) => s.copyWith(board: BoardMode.twoD));
        return _fail();
      }
      _medium = medium;
      final Detail best;
      // Never guessed from the speed of medium: a warm phone may manage one and not the other.
      if (BoardQuality.forSpeed(medium) != BoardQuality.low) {
        final high = await speed(Detail.high, orElse: Detail.medium);
        if (high == null) {
          // Before the marker goes: the game must not go on in a detail that nobody knows to be safe.
          await _show(_wanted(_settings.value) ?? Detail.medium);
          return;
        }
        best = high >= 56 ? Detail.high : Detail.medium;
      } else {
        final low = await speed(Detail.low, orElse: Detail.low);
        if (low == null) return;
        best = Detail.low;
        if (low < _tooSlow) {
          debugPrint('BOARD3D is too slow here; using 2D');
          _settings.change((s) => s.copyWith(board: BoardMode.twoD));
        }
      }
      debugPrint('BOARD3D detail is ${best.name}');
      _settings.change((s) => s.copyWith(measured: best));
    } finally {
      _measuring = false;
      if (_safe != null) unawaited(_remove(_store, _test));
      _safe = null;
      // Interrupted, or nothing was drawn: once more, unless the board is covered. Then it starts when that ends.
      if (available.value && open()) unawaited(_measure());
    }
  }

  /// Null until the phone has been measured.
  static Detail? _wanted(Settings s) => s.detail == Detail.auto ? s.measured : s.detail;
  static BoardQuality _quality(Detail d) => switch (d) {
    Detail.high => BoardQuality.high,
    Detail.low => BoardQuality.low,
    Detail.medium || Detail.auto => BoardQuality.medium,
  };

  void _onSettings() {
    if (_opening == null || _starting || !available.value) return;
    final wanted = _wanted(_settings.value);
    if (_settings.value.board == BoardMode.threeD) unawaited(_wear(_settings.value.look));
    unawaited(_show(wanted ?? Detail.medium));
    if (wanted == null) unawaited(_measure());
  }

  /// Another look is another scene. The old one goes first; a phone may not have the memory for both.
  Future<void> _wear(Look l) {
    _nextLook = l;
    return _work = _work.then((_) async {
      final old = _engine.value, next = _nextLook;
      if (old == null || next == _look) return;
      final watch = Stopwatch()..start();
      await _marked(() async {
        try {
          _engine.value = null;
          WidgetsBinding.instance.scheduleFrame();
          await WidgetsBinding.instance.endOfFrame;
          await old.close().timeout(const Duration(seconds: 5));
          _engine.value = await Board3DEngine.open(look: _scene(next), quality: _quality(_shown ?? Detail.medium));
          _look = next;
          debugPrint('BOARD3D ${next.name} ready after ${watch.elapsedMilliseconds} ms');
        } on Object catch (e, s) {
          debugPrint('BOARD3D look failed: $e\n$s');
          _hung = e is TimeoutException;
          _fail();
        }
      });
      _onSettings();
    });
  }

  Future<void> _show(Detail d) {
    _next = d;
    return _work = _work.then((_) async {
      final e = _engine.value, next = _next!;
      if (e == null || next == _shown) return;
      try {
        await e.setQuality(_quality(next));
        _shown = next;
      } on Object catch (error) {
        debugPrint('BOARD3D detail not changed: $error');
      }
    });
  }

  @override
  Widget build(
    BoardView view, {
    SquareTapped? onSquareTapped,
    MoveDragged? onMoveDragged,
    MoveDragged? onMoveRefused,
    PieceLanded? onLanded,
  }) {
    _opening ??= _open();
    final quiet = view.legalMoves.isNotEmpty;
    if (quiet != _quiet) {
      _quiet = quiet;
      _disturbed++;
      if (quiet) unawaited(_measure());
    }
    return ValueListenableBuilder(
      valueListenable: _engine,
      builder: (context, engine, _) => ColoredBox(
        color: _settings.value.look.ground,
        child: engine == null
            ? _Waiting(_settings.value.look.dim)
            : _OnScreen(
                key: ObjectKey(engine),
                changed: (on) {
                  _boards += on ? 1 : -1;
                  _disturbed++;
                  if (!on) return;
                  engine.setFlat(false).ignore();
                  final first = _seen != engine;
                  _seen = engine;
                  unawaited(first ? _firstPicture() : _measure());
                },
                veil: engine == _seen ? null : _settings.value.look.ground,
                child: Board3D(
                  engine: engine,
                  view: view,
                  onSquareTapped: onSquareTapped,
                  onMoveDragged: onMoveDragged,
                  onMoveRefused: onMoveRefused,
                  onLanded: onLanded,
                ),
              ),
      ),
    );
  }
}

/// A small ring while a scene opens. It comes slowly, so that a fast phone hardly shows it.
class _Waiting extends StatelessWidget {
  const _Waiting(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: .7),
    duration: const Duration(milliseconds: 900),
    curve: const Interval(.4, 1),
    builder: (_, a, child) => Opacity(opacity: a, child: child),
    child: Center(
      child: SizedBox.square(
        dimension: 32,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: color, semanticsLabel: texts.openingBoard),
      ),
    ),
  );
}

/// Tells when its child is really drawn: in the tree, and on the page in front.
class _OnScreen extends StatefulWidget {
  const _OnScreen({super.key, required this.changed, required this.child, this.veil});

  /// Covers the first frames of a new scene and then fades.
  final Color? veil;
  final void Function(bool on) changed;
  final Widget child;
  @override
  State<_OnScreen> createState() => _OnScreenState();
}

class _OnScreenState extends State<_OnScreen> {
  bool _on = false;

  /// The page whose board is drawn. Two pages overlap while one slides over the other, but the engine has one picture:
  /// when the older page went, it would take the picture of the newer one with it.
  static _OnScreenState? _owner;
  late final _veil = widget.veil;

  @override
  void initState() {
    super.initState();
    _veil;
  }

  void _set(bool on) {
    if (on == _on) return;
    _on = on;
    if (on && _owner != this) {
      final before = _owner;
      _owner = this;
      if (before != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (before.mounted) before.setState(() {});
        });
      }
    }
    widget.changed(on);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _set(ModalRoute.isCurrentOf(context) ?? true);
  }

  @override
  void dispose() {
    _set(false);
    if (_owner == this) _owner = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _owner != null && _owner != this
      ? const SizedBox.expand()
      : _veil == null
      ? widget.child
      : Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            IgnorePointer(
              child: TweenAnimationBuilder(
                tween: Tween(begin: 1.0, end: 0.0),
                duration: const Duration(milliseconds: 700),
                curve: const Interval(.3, 1, curve: Curves.easeOut),
                builder: (_, a, _) => a == 0 ? const SizedBox.shrink() : ColoredBox(color: _veil.withValues(alpha: a)),
              ),
            ),
          ],
        );
}
