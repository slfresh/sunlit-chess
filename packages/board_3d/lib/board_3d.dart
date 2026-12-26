/// The real 3D board. Open a [Board3DEngine] once, then show [Board3D] with it.
library;

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/widgets.dart' hide View;
import 'package:thermion_flutter/thermion_flutter.dart' hide Texture;
// Pinned to 0.8.0: the public widget cannot redraw after a new surface or scale smoothly.
// ignore: implementation_imports
import 'package:thermion_flutter/src/platform/src/platform_texture_descriptor.dart';

import 'src/engine.dart';

export 'src/engine.dart' show Board3DEngine, BoardLook, BoardQuality, MarkColour;

class Board3D extends StatefulWidget {
  const Board3D({
    super.key,
    required this.engine,
    required this.view,
    this.onSquareTapped,
    this.onMoveDragged,
    this.onMoveRefused,
    this.onLanded,
  });
  final Board3DEngine engine;
  final BoardView view;
  final SquareTapped? onSquareTapped;
  final MoveDragged? onMoveDragged;

  /// A piece was dropped on a square where it cannot go. Not called for its own square or beside the board.
  final MoveDragged? onMoveRefused;
  final PieceLanded? onLanded;
  @override
  State<Board3D> createState() => _Board3DState();
}

class _Board3DState extends State<Board3D> {
  int? _shown;
  Square? _dragged;
  Offset? _finger;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(Board3D old) {
    super.didUpdateWidget(old);
    _update(changed: !identical(old.view, widget.view) || old.engine != widget.engine);
  }

  void _update({bool changed = true}) {
    widget.engine.onLanded = (l) => widget.onLanded?.call(l);
    if (changed) widget.engine.show(widget.view);
  }

  void _tapped(Square? square) {
    if (!widget.engine.skipEnding()) widget.onSquareTapped?.call(square);
  }

  Widget _surface(PlatformTextureDescriptor? d, View view) {
    if (d == null) return const SizedBox.shrink();
    if (d.flutterTextureId != _shown) {
      _shown = d.flutterTextureId;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.engine.redraw(8));
    }
    return Texture(textureId: d.flutterTextureId, filterQuality: FilterQuality.low);
  }

  Future<void> _prepare(PlatformTextureDescriptor d) => widget.engine.camera.setProjectionFromVerticalFieldOfView(
    Board3DEngine.fovY,
    Board3DEngine.near,
    Board3DEngine.far,
    d.width / d.height,
  );

  void _endDrag({bool cancelled = false}) {
    final e = widget.engine, from = _dragged;
    _dragged = null;
    if (from == null) return e.endOrbit();
    final finger = cancelled ? null : _finger, under = finger == null ? null : e.groundAt(finger);
    final to = e.drop(finger);
    if (to != null) return widget.onMoveDragged?.call(from, to);
    if (under != null && under != from) widget.onMoveRefused?.call(from, under);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final mq = MediaQuery.of(context), e = widget.engine;
      e.reduceMotion = mq.disableAnimations;
      e.resize(box.biggest);
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (d) => _tapped(e.squareAt(d.localPosition)),
            onPanStart: (d) {
              _finger = d.localPosition;
              _dragged = widget.onMoveDragged == null
                  ? null
                  : e.grab(d.localPosition, any: widget.onMoveRefused != null);
              if (_dragged == null) e.startOrbit();
            },
            onPanUpdate: (d) {
              _finger = d.localPosition;
              _dragged == null ? e.orbitBy(d.delta.dx, d.delta.dy) : e.dragTo(d.localPosition);
            },
            onPanEnd: (_) => _endDrag(),
            onPanCancel: () => _endDrag(cancelled: true),
            child: ValueListenableBuilder(
              valueListenable: e.qualityNow,
              builder: (_, quality, _) => MediaQuery(
                data: mq.copyWith(devicePixelRatio: mq.devicePixelRatio * quality.scale),
                child: ThermionWidgetInternal(
                  view: e.viewer.view,
                  surfaceWidgetBuilder: _surface,
                  onTexturePreparing: _prepare,
                ),
              ),
            ),
          ),
          BoardSemantics(view: widget.view, rectOf: e.rectOf, onTap: _tapped),
        ],
      );
    },
  );
}
