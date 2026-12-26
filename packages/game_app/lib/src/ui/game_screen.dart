import 'dart:async';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../opponents.dart';
import '../services.dart';
import '../words.dart';
import 'game_page.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.services, required this.saved, required this.onNewGame});
  final AppServices services;
  final SavedGame saved;

  /// Opens the page for a new game in place of this one.
  final void Function(BuildContext context) onNewGame;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final GameController c = GameController(
    saved: widget.saved,
    opponent: widget.services.opponent,
    analyst: widget.services.analyst,
    library: widget.services.library,
    settings: widget.services.settings,
    feedback: widget.services.feedback,
  );

  Side get _you => c.setup.human;
  String get _name => c.setup.level.playerName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_watch);
    _watch();
  }

  /// Settings or the rules lie on top: the clock waits.
  bool _covered = false;

  /// The screen stays on while a clock runs.
  void _watch() => widget.services.keepAwake(this, c.game.clock?.running != null && !c.game.isOver);

  Future<void> _openSettings() async {
    _covered = true;
    unawaited(c.pause());
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(services: widget.services)));
    _covered = false;
    if (mounted) c.resume();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return _covered ? null : c.resume();
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) unawaited(c.pause());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_watch);
    widget.services.keepAwake(this, false);
    // Not right now: the home page listens to the save, and it cannot redraw while this page is being removed.
    unawaited(Future.microtask(c.pause).whenComplete(c.dispose));
    super.dispose();
  }

  Future<void> _resign() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resign this game?'),
        content: Text('$_name will win.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep playing')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Resign')),
        ],
      ),
    );
    if (yes ?? false) c.resign();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => PopScope(
      // Before the page behind can continue the same game. A second game would share this one's engine.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(c.pause());
      },
      child: _page(context),
    ),
  );

  Widget _page(BuildContext context) => GamePage(
    services: widget.services,
    title: timeWords(c.setup.time),
    view: c.view,
    you: _you,
    opponent: Seat(name: _name, about: 'Computer, ${c.setup.level.title.toLowerCase()} level'),
    player: Seat(name: 'You', about: _status()),
    start: c.game.positionAt(0),
    moves: [for (final m in c.game.moves) m.san],
    ply: c.ply,
    onPly: c.goTo,
    timeLeft: c.game.clock == null ? null : (side) => c.timeLeft(side)!,
    clockTick: c.clockTick,
    running: c.game.isOver ? null : c.game.turn,
    onSquareTapped: c.tap,
    onMoveDragged: c.drag,
    onLanded: c.landed,
    promoting: c.promoting != null,
    onPromote: c.promote,
    menu: [
      PopupMenuItem(value: c.undo, enabled: c.canUndo, child: const Text('Take back')),
      if (!c.game.isOver) PopupMenuItem(value: c.offerDraw, enabled: c.yourTurn, child: const Text('Offer a draw')),
      if (c.game.canClaimDraw) PopupMenuItem(value: c.claimDraw, child: const Text('Claim a draw')),
      PopupMenuItem(value: _openSettings, child: const Text('Settings')),
    ],
    actions: _actions(context),
  );

  String _status() {
    if (c.notice case final n?) return n;
    if (c.game.result case final r?) {
      final (title, why) = resultWords(r, _you, _name);
      return '$title. $why';
    }
    if (c.lookingBack) return 'Looking back. Tap the board to return';
    if (c.problem case final p?) return p;
    if (c.thinking) return '$_name is thinking';
    final check = c.game.position.isCheck ? ', you are in check' : ', your move';
    return '${colourName(_you)}$check';
  }

  List<Widget> _actions(BuildContext context) => [
    if (c.game.isOver) ...[
      if (c.game.moves.isNotEmpty)
        Expanded(
          child: PanelButton(
            label: 'Review',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReviewScreen(services: widget.services, saved: SavedGame(c.setup, c.game)),
              ),
            ),
          ),
        ),
      Expanded(
        child: PanelButton(label: 'New game', strong: true, onPressed: () => widget.onNewGame(context)),
      ),
    ] else if (c.problem != null)
      Expanded(
        flex: 2,
        child: PanelButton(label: 'Try again', icon: Icons.refresh, strong: true, onPressed: c.retry),
      )
    else ...[
      Expanded(
        child: PanelButton(
          label: 'Hint',
          icon: Icons.lightbulb_outline,
          busy: c.hinting,
          onPressed: c.yourTurn && !c.lookingBack ? c.hint : null,
        ),
      ),
      Expanded(
        child: PanelButton(label: 'Resign', icon: Icons.flag_outlined, onPressed: _resign),
      ),
    ],
  ];
}
