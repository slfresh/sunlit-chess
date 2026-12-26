import 'package:board_2d/board_2d.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../material_count.dart';
import '../services.dart';
import '../settings.dart';
import '../text/move_text.dart';
import '../text/texts.dart';
import '../theme.dart';
import '../words.dart';
import 'widgets.dart';

/// One player as the page shows them.
class Seat {
  const Seat({this.name, required this.about, this.spoken, this.picture});

  /// Null for the player, and for a friend without a name.
  final String? name;
  final String about;

  /// For screen readers in place of [about], where that changes too often to be said each time.
  final String? spoken;
  final Widget? picture;
}

/// The game page of the approved design, for every kind of game: the board fills the screen in 3D, or stands between
/// the players in 2D.
class GamePage extends StatelessWidget {
  const GamePage({
    super.key,
    required this.services,
    required this.title,
    required this.view,
    required this.you,
    required this.opponent,
    required this.player,
    required this.start,
    required this.moves,
    required this.ply,
    required this.onPly,
    required this.menu,
    required this.actions,
    required this.onSquareTapped,
    required this.onMoveDragged,
    required this.onMoveRefused,
    required this.onLanded,
    this.timeLeft,
    this.clockTick,
    this.running,
    this.promoting = false,
    this.onPromote,
  });

  final AppServices services;
  final String title;
  final BoardView view;
  final Side you;
  final Seat opponent, player;

  /// The first position and the moves since, as text.
  final Position start;
  final List<String> moves;
  final int ply;
  final ValueChanged<int> onPly;
  final List<PopupMenuEntry<void Function()>> menu;

  /// The buttons beside the 3D/2D switch.
  final List<Widget> actions;
  final SquareTapped onSquareTapped;
  final MoveDragged onMoveDragged, onMoveRefused;
  final PieceLanded onLanded;

  /// Null without a clock. [clockTick] redraws only the clocks.
  final Duration Function(Side side)? timeLeft;
  final Listenable? clockTick;
  final Side? running;
  final bool promoting;
  final ValueChanged<Role?>? onPromote;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: Listenable.merge([services.settings, services.board3D?.available]),
      builder: (context, _) {
        final s = services.settings.value, provider = services.board3D;
        final can3D = provider?.available.value ?? false, in3D = can3D && s.board == BoardMode.threeD;
        final look = in3D && !provider!.looks.contains(s.look) ? Look.window : s.look;
        return Theme(
          data: look.material,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: look.ink, fontFamily: look.font, package: 'game_app'),
            child: _changeOver(
              in3D,
              Stack(
                fit: StackFit.expand,
                children: [
                  if (in3D)
                    provider!.build(
                      view,
                      onSquareTapped: onSquareTapped,
                      onMoveDragged: onMoveDragged,
                      onMoveRefused: onMoveRefused,
                      onLanded: onLanded,
                    )
                  else
                    const SceneBackground(quiet: true, child: SizedBox.expand()),
                  SafeArea(
                    child: _fitted(
                      (context, compact) => Column(
                        children: [
                          _top(context),
                          if (in3D) const Spacer(flex: 4),
                          _player(context, you.opposite, compact, in3D),
                          if (in3D)
                            const Spacer(flex: 36)
                          else
                            Expanded(
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Board2D(
                                    view: view,
                                    theme: board2DTheme(look),
                                    coordinates: s.coordinates,
                                    onSquareTapped: onSquareTapped,
                                    onMoveDragged: onMoveDragged,
                                    onMoveRefused: onMoveRefused,
                                    onLanded: onLanded,
                                  ),
                                ),
                              ),
                            ),
                          _player(context, you, compact, in3D),
                          if (!compact) _MoveList(start: start, moves: moves, ply: ply, onPly: onPly),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                            child: Narrow(
                              child: Row(
                                spacing: 10,
                                children: [
                                  if (can3D)
                                    Expanded(child: BoardSwitch(s.board, (m) => _switch(provider!, m, in3D: in3D))),
                                  ...actions,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (promoting) PromotionPicker(side: you, onPicked: onPromote!),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  /// Coming back to 3D, the flat board stays for a moment and then fades: the scene needs a few frames to appear.
  /// The other way there is nothing to hide, and two 3D boards must never be alive together.
  Widget _changeOver(bool in3D, Widget child) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 1),
    reverseDuration: Duration(milliseconds: in3D ? 1 : 420),
    switchInCurve: const Threshold(0),
    switchOutCurve: const Interval(0, .5),
    layoutBuilder: (current, old) => Stack(
      fit: StackFit.expand,
      children: [
        // The page that is leaving lies on top, but taps and screen readers already belong to the new one.
        for (final page in [?current, ...old])
          IgnorePointer(
            key: page.key,
            ignoring: page != current,
            child: ExcludeSemantics(excluding: page != current, child: page),
          ),
      ],
    ),
    child: KeyedSubtree(key: ValueKey(in3D), child: child),
  );

  /// The camera rises until the board looks flat, and only then the flat board takes its place.
  Future<void> _switch(Board3DProvider provider, BoardMode m, {required bool in3D}) async {
    if (in3D && !await provider.setFlat(m == BoardMode.twoD)) return;
    services.settings.change((s) => s.copyWith(board: m));
  }

  /// On a short screen the board needs the room more than names and moves do.
  Widget _fitted(Widget Function(BuildContext context, bool compact) build) => LayoutBuilder(
    builder: (context, box) {
      final text = MediaQuery.textScalerOf(context).scale(16) / 16;
      final compact = box.maxHeight - box.maxWidth < 330 * text.clamp(1, 1.4);
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: compact ? 1.15 : 1.4,
        child: Builder(builder: (context) => build(context, compact)),
      );
    },
  );

  Widget _top(BuildContext context) => Row(
    children: [
      const BackButton(),
      Expanded(
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, shadows: LookTheme.of(context).textShadow),
        ),
      ),
      if (menu.isEmpty)
        const SizedBox(width: 48)
      else
        PopupMenuButton<void Function()>(
          tooltip: texts.more,
          icon: const Icon(Icons.more_horiz),
          onSelected: (run) => run(),
          itemBuilder: (_) => menu,
        ),
    ],
  );

  /// Spoken before the state of the game, because a move is otherwise only seen.
  String get _lastMove {
    if (moves.isEmpty || ply != moves.length) return '';
    final move = MoveParts.of(moves.last);
    if (move == null) return '';
    return '${view.position.turn == you ? texts.opponentMoved(opponent.name, move) : texts.youMoved(move)} ';
  }

  Widget _player(BuildContext context, Side side, bool compact, bool in3D) {
    final look = LookTheme.of(context), own = side == you, board = view.position.board, seat = own ? player : opponent;
    final taken = lostPieces(start.board, board, side.opposite), ahead = lead(board, side);
    final captured = SizedBox(
      height: 26,
      child: Row(
        children: [
          for (final r in taken)
            Align(
              widthFactor: .62,
              child: PieceImage(
                piece: Piece(color: side.opposite, role: r),
                theme: board2DTheme(look),
                size: 26,
              ),
            ),
          if (ahead > 0)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                '+$ahead',
                style: TextStyle(fontSize: 15, color: look.dim, shadows: look.textShadow),
              ),
            ),
        ],
      ),
    );
    final lying = in3D && !compact, showLead = lying && ahead > 0;
    final name = Text.rich(
      TextSpan(
        text: own ? texts.you : seat.name ?? texts.yourFriend,
        children: [
          if (showLead)
            TextSpan(
              text: '   +$ahead',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: look.dim),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: compact ? 18 : 23, fontWeight: FontWeight.w700, shadows: look.textShadow),
    );
    final about = Semantics(
      liveRegion: own,
      label: '${own ? _lastMove : ''}${seat.spoken ?? seat.about}',
      excludeSemantics: true,
      child: Text(
        seat.about,
        style: TextStyle(fontSize: 16, color: look.dim, shadows: look.textShadow),
      ),
    );
    final picture = seat.picture == null || compact
        ? null
        : Padding(padding: const EdgeInsets.only(right: 12), child: seat.picture);
    final clock = timeLeft == null
        ? null
        : ListenableBuilder(
            listenable: clockTick ?? const AlwaysStoppedAnimation(0),
            builder: (_, _) => _clock(look, side, compact ? 30 : 44),
          );
    if (own && lying) {
      // The pieces you took stand on the table here, beside your clock and above your name.
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Align(alignment: Alignment.centerRight, child: clock),
            ),
            Row(
              children: [
                ?picture,
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, about]),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ?picture,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (own && !compact && !in3D) captured,
              name,
              if (!own && !compact) ...[about, if (!in3D) captured],
            ],
          ),
        ),
        ?clock,
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: !own
          ? row
          // The whole width for these words, and always the same height: the flat board must not move under a finger.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                if (in3D) about else TwoLines(style: const TextStyle(fontSize: 16), child: about),
              ],
            ),
    );
  }

  Widget _clock(Look look, Side side, double size) {
    final left = timeLeft!(side), active = running == side;
    final low = active && left < const Duration(seconds: 15);
    return Semantics(
      label: side == you ? texts.yourTime(clockText(left)) : texts.opponentTime(opponent.name, clockText(left)),
      excludeSemantics: true,
      child: Text(
        clockText(left),
        style: TextStyle(
          fontSize: size,
          height: 1.05,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures(), fullHeightDigits],
          color: low ? (look.dark ? const Color(0xFFFF9A7A) : const Color(0xFFB3261E)) : (active ? look.ink : look.dim),
          shadows: look.textShadow,
        ),
      ),
    );
  }
}

class BoardSwitch extends StatefulWidget {
  const BoardSwitch(this.mode, this.onChanged, {super.key});
  final BoardMode mode;
  final Future<void> Function(BoardMode m) onChanged;
  @override
  State<BoardSwitch> createState() => _BoardSwitchState();
}

class _BoardSwitchState extends State<BoardSwitch> {
  /// What was tapped, while the camera is still on its way.
  BoardMode? _next;

  Future<void> _tap(BoardMode m) async {
    setState(() => _next = m);
    await widget.onChanged(m);
    if (mounted && _next == m) setState(() => _next = null);
  }

  @override
  Widget build(BuildContext context) {
    final mode = _next ?? widget.mode;
    final look = LookTheme.of(context), r = BorderRadius.circular(look.radius);
    return Material(
      color: look.panel,
      borderRadius: r,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final m in BoardMode.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: m == mode,
                  label: m == BoardMode.threeD ? texts.board3D : texts.board2D,
                  excludeSemantics: true,
                  onTap: () => _tap(m),
                  child: InkWell(
                    borderRadius: r,
                    onTap: () => _tap(m),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: m == mode ? look.accent : const Color(0x00000000),
                        borderRadius: r,
                      ),
                      child: Text(
                        m == BoardMode.threeD ? '3D' : '2D',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: m == mode ? look.onAccent : look.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// All moves in one line; a tap shows the board after that move.
class _MoveList extends StatefulWidget {
  const _MoveList({required this.start, required this.moves, required this.ply, required this.onPly});
  final Position start;
  final List<String> moves;
  final int ply;
  final ValueChanged<int> onPly;
  @override
  State<_MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<_MoveList> {
  final _current = GlobalKey();
  int _shown = -1;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), start = widget.start, moves = widget.moves, ply = widget.ply;
    if (_shown != ply) {
      _shown = ply;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _current.currentContext;
        if (at != null) Scrollable.ensureVisible(at, alignment: .8, duration: const Duration(milliseconds: 200));
      });
    }
    final offset = start.turn == Side.white ? 0 : 1;
    return SizedBox(
      height: 48,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            for (var i = 0; i < moves.length; i++) ...[
              if ((i + offset).isEven || i == 0)
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 2),
                  child: Text(
                    '${start.fullmoves + (i + offset) ~/ 2}${(i + offset).isOdd ? '…' : ''}',
                    style: TextStyle(fontSize: 17, color: look.dim, shadows: look.textShadow),
                  ),
                ),
              InkWell(
                key: i == ply - 1 ? _current : null,
                borderRadius: BorderRadius.circular(6),
                onTap: () => widget.onPly(i + 1),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44),
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(vertical: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(
                    color: i == ply - 1 ? look.accent : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    moveText(moves[i]),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      color: i == ply - 1 ? look.onAccent : look.ink,
                      shadows: i == ply - 1 ? null : look.textShadow,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
