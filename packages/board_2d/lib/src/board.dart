import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'geometry.dart';
import 'gestures.dart';
import 'motion.dart';
import 'painters.dart';
import 'pieces.dart';
import 'surface_painter.dart';
import 'theme.dart';

/// The flat board. Always square, as large as its space allows.
class Board2D extends StatefulWidget {
  const Board2D({
    super.key,
    required this.view,
    required this.theme,
    this.onSquareTapped,
    this.onMoveDragged,
    this.onMoveRefused,
    this.onLanded,
    this.coordinates = true,
  });

  final BoardView view;
  final BoardTheme2D theme;
  final SquareTapped? onSquareTapped;
  final MoveDragged? onMoveDragged;

  /// A piece was dropped on a square where it cannot go. Not called for its own square or beside the board.
  final MoveDragged? onMoveRefused;

  /// Called once for a move that was played, when its piece touches the board. Going back in a game does not
  /// land, and a jump forward over many moves lands once.
  final PieceLanded? onLanded;
  final bool coordinates;

  /// Loads the pieces ahead of time, so that the first board does not appear empty for a moment.
  static Future<void> preload(BoardTheme2D theme) => PieceArt.load(theme);

  @override
  State<Board2D> createState() => _Board2DState();
}

class _Drag {
  _Drag({required this.from, required this.piece, required this.lift, required this.scale});
  final Square from;
  final Piece piece;

  /// From the finger to the middle of the piece, so that the finger does not hide it.
  final Offset lift;
  final double scale;
}

class _Board2DState extends State<Board2D> with SingleTickerProviderStateMixin {
  static const _travel = Duration(milliseconds: 220), _settle = Duration(milliseconds: 90);

  late final _progress = AnimationController(vsync: this, value: 1)..addStatusListener(_onStatus);
  final _hovered = ValueNotifier<Square?>(null);
  final _lifted = ValueNotifier<Offset>(Offset.zero);

  late List<Sprite> _sprites = _still(widget.view);
  late BoardGeometry _geometry;
  PieceArt? _art;
  _Drag? _drag;

  /// The dropped piece waits on its square for the new position. Without one it goes home.
  bool _dropped = false;
  BoardLanding? _landing;

  static List<Sprite> _still(BoardView view) => [
    for (final MapEntry(:key, :value) in piecesOf(view.position).entries) Sprite.still(value, key),
  ];

  @override
  void initState() {
    super.initState();
    _loadArt();
  }

  void _loadArt() {
    final theme = widget.theme;
    final ready = PieceArt.of(theme);
    if (ready != null) {
      _art = ready;
      return;
    }
    PieceArt.load(theme).then((art) {
      if (mounted && widget.theme == theme) setState(() => _art = art);
    });
  }

  @override
  void didUpdateWidget(Board2D old) {
    super.didUpdateWidget(old);
    if (old.theme != widget.theme) _loadArt();
    final before = old.view.position, view = widget.view;
    if (before.board != view.position.board || before.ply != view.position.ply) _show(view, before);
    final drag = _drag;
    if (drag != null && !(_canDrag(drag.from) && view.position.board.pieceAt(drag.from)?.role == drag.piece.role)) {
      _drag = null;
      _hovered.value = null;
    }
  }

  void _show(BoardView view, Position before) {
    final forward = view.position.ply > before.ply, last = view.lastMove;
    // A move cut short by the next one still lands. One that is taken back in the air never does.
    if (_landing != null && forward) _landSoon(_landing!);
    _landing = null;
    final still = MediaQuery.disableAnimationsOf(context);
    final landing = view.animate && forward && last != null
        ? BoardLanding(
            move: last,
            capture: view.position.board.occupied.size < before.board.occupied.size,
            check: view.position.isCheck,
          )
        : null;
    if (!view.animate || still) {
      _dropped = false;
      _sprites = _still(view);
      _progress.value = 1;
      if (landing != null) _landSoon(landing);
      return;
    }
    _landing = landing;
    _animateTo(view);
  }

  void _animateTo(BoardView view) {
    final now = _progress.value;
    _sprites = planMotion(_sprites, now, piecesOf(view.position));
    // A piece that was dropped is nearly there already; only what else moves needs the full time.
    final near = _dropped && _sprites.every((s) => !s.moves || (s.to - s.from).distance < 1.5);
    _dropped = false;
    _run(near ? _settle : _travel);
  }

  void _run(Duration duration) => _progress
    ..duration = duration
    ..forward(from: 0);

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final landing = _landing;
    _landing = null;
    if (_dropped) setState(() => _animateTo(widget.view));
    if (landing != null) widget.onLanded?.call(landing);
  }

  /// After this frame, because a new view arrives while widgets are being built.
  void _landSoon(BoardLanding landing) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.onLanded?.call(landing);
  });

  /// A piece that cannot move can be lifted as well, when somebody wants to say why it cannot.
  bool _canDrag(Square? square) {
    final BoardView(:legalMoves, :position) = widget.view;
    if (widget.onMoveDragged == null || square == null || legalMoves.isEmpty) return false;
    return (legalMoves[square]?.isNotEmpty ?? false) ||
        (widget.onMoveRefused != null && position.board.sideAt(square) == position.turn);
  }

  void _startDrag(Offset down, Offset position, PointerDeviceKind kind) {
    final from = _geometry.squareAt(down), piece = from == null ? null : widget.view.position.board.pieceAt(from);
    if (piece == null || !_canDrag(from)) return;
    final touch = kind == PointerDeviceKind.touch;
    setState(() {
      _drag = _Drag(
        from: from!,
        piece: Piece(color: piece.color, role: piece.role),
        lift: Offset(0, touch ? -.7 * _geometry.square : 0),
        scale: touch ? 1.6 : 1.2,
      );
    });
    _moveDrag(position);
  }

  void _moveDrag(Offset position) {
    final drag = _drag;
    if (drag == null) return;
    _lifted.value = position + drag.lift;
    final square = _geometry.squareAt(position);
    _hovered.value = square != null && (widget.view.legalMoves[drag.from]?.has(square) ?? false) ? square : null;
  }

  void _endDrag(Offset? position) {
    final drag = _drag;
    if (drag == null) return;
    if (position != null) _moveDrag(position);
    final target = position == null ? null : _hovered.value;
    final from = _geometry.cellAt(_lifted.value), still = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _drag = null;
      _hovered.value = null;
      if (still) return;
      _dropped = target != null;
      _sprites = [
        for (final sprite in planMotion(_sprites, _progress.value, piecesOf(widget.view.position)))
          if (sprite.square != drag.from) sprite,
        Sprite(
          piece: drag.piece,
          square: drag.from,
          from: from,
          to: BoardGeometry.cellOf(target ?? drag.from),
          scaleFrom: drag.scale,
        ),
      ];
      _run(target != null ? _settle : _travel);
    });
    if (target != null) return widget.onMoveDragged?.call(drag.from, target);
    final under = position == null ? null : _geometry.squareAt(position);
    // Put back where it was: that was a tap with an unsteady finger.
    if (under == drag.from) return widget.onSquareTapped?.call(under);
    if (under != null) widget.onMoveRefused?.call(drag.from, under);
  }

  @override
  void dispose() {
    _progress.dispose();
    _hovered.dispose();
    _lifted.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    widthFactor: 1,
    heightFactor: 1,
    child: AspectRatio(aspectRatio: 1, child: LayoutBuilder(builder: (context, box) => _board(context, box.maxWidth))),
  );

  Widget _board(BuildContext context, double side) {
    final Board2D(:view, :theme) = widget;
    final drag = _drag, art = _art;
    final geometry = _geometry = BoardGeometry(
      side: side,
      orientation: view.orientation,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
    Widget layer(CustomPainter painter) => Positioned.fill(
      child: RepaintBoundary(child: CustomPaint(painter: painter)),
    );
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        BoardGestureRecognizer: GestureRecognizerFactoryWithHandlers<BoardGestureRecognizer>(
          () => BoardGestureRecognizer(debugOwner: this),
          (recognizer) => recognizer
            ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
            ..canDrag = ((position) => _canDrag(_geometry.squareAt(position)))
            ..onTap = ((position) => widget.onSquareTapped?.call(_geometry.squareAt(position)))
            ..onDragStart = _startDrag
            ..onDragUpdate = _moveDrag
            ..onDragEnd = _endDrag
            ..onDragCancel = (() => _endDrag(null)),
        ),
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          layer(
            SurfacePainter(
              theme: theme,
              geometry: geometry,
              coordinates: widget.coordinates,
              font: DefaultTextStyle.of(context).style,
            ),
          ),
          layer(
            MarksPainter(
              marks: Marks.of(view, dragged: drag?.from),
              theme: theme,
              geometry: geometry,
              hovered: _hovered,
            ),
          ),
          layer(
            PiecesPainter(sprites: _sprites, progress: _progress, art: art, geometry: geometry, dragged: drag?.from),
          ),
          if (view.arrows.isNotEmpty) layer(ArrowsPainter(arrows: view.arrows, theme: theme, geometry: geometry)),
          if (drag != null && art != null)
            layer(
              LiftedPainter(piece: drag.piece, center: _lifted, scale: drag.scale, art: art, square: geometry.square),
            ),
          BoardSemantics(view: view, rectOf: geometry.rectOf, onTap: (square) => widget.onSquareTapped?.call(square)),
        ],
      ),
    );
  }
}
