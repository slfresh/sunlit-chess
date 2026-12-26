// The 3D board on thermion: scene, camera, pieces, taps, and drawing only when something changes.
// All engine writes happen in the request-frame hook, just before a frame is drawn. See docs/milestone-1.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase;

import 'package:board_api/board_api.dart';
import 'package:board_api/change.dart';
import 'package:board_api/scene.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:dartchess/dartchess.dart' as chess show File;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' hide View;
import 'package:thermion_flutter/thermion_flutter.dart' hide Texture;

/// How the board is drawn. [paintedWood] uses wood with the light already in the picture: much cheaper. Real shadows
/// do not fall on it, so each piece then carries a ready-made picture of its own.
enum BoardQuality {
  high(shadow: 2048, msaa: true),
  medium(shadow: 1024, scale: .85),
  low(scale: .85, paintedWood: true);

  const BoardQuality({this.shadow = 0, this.msaa = false, this.scale = 1, this.paintedWood = false});
  final int shadow;
  final bool msaa, paintedWood;
  final double scale;

  /// The best quality for a phone that draws Medium at [mediumFps]. Around 60 the screen may be the limit and not the
  /// phone, so High is worth a try as well.
  static BoardQuality forSpeed(double mediumFps) => mediumFps >= 85
      ? high
      : mediumFps >= 54
      ? medium
      : low;
}

/// Red, green, blue in linear light (above 1 glows) and how strongly it covers.
typedef MarkColour = (double, double, double, double);

/// One look of the board: its files, its light, and the colours of the marks. All looks have the same parts in
/// board.glb. A look is chosen in [Board3DEngine.open]; to change it, close the engine and open a new one.
class BoardLook {
  const BoardLook({
    required this.folder,
    required this.sunColour,
    required this.sunLux,
    required this.sunDirection,
    required this.lightTurn,
    required this.exposure,
    required this.contrast,
    required this.saturation,
    this.distance = 35,
    required this.edge,
    required this.table,
    required this.from,
    required this.to,
    required this.check,
    required this.selected,
    required this.target,
    required this.hint,
    required this.arrow,
    required this.threat,
  });

  /// Below packages/board_3d/assets.
  final String folder;
  final (double, double, double) sunColour, sunDirection;
  final double sunLux;

  /// Degrees the light map is turned, to match the approved picture.
  final double lightTurn;
  final double exposure, contrast, saturation;

  /// From the camera to the board, in squares.
  final double distance;

  /// From the middle of the board to its edge, and the height of the table; the board's top is 0.
  final double edge, table;
  final MarkColour from, to, check, selected, target, hint, arrow, threat;

  static const window = BoardLook(
    folder: 'window',
    sunColour: (1, .80, .55),
    sunLux: 200000,
    sunDirection: (.6764, -.6428, .3596),
    lightTurn: 130,
    exposure: .03,
    contrast: 1.25,
    saturation: 1.03,
    edge: 4.42,
    table: -.434,
    from: (1.35, .42, .01, .6),
    to: (1.5, .47, .01, .68),
    check: (2.2, .06, .03, .72),
    selected: (2.4, .85, .03, .62),
    target: (2.6, 1.5, .45, .8),
    hint: (.35, 1.6, .8, .9),
    arrow: (.35, 1.5, .75, .78),
    threat: (1.05, .012, .006, .9),
  );

  // The next two were fitted in Blender (chess-art/scripts/fit_look_grade.py), not yet on a phone.
  static const porcelain = BoardLook(
    folder: 'porcelain',
    sunColour: (1, .863, .672),
    sunLux: 101200,
    sunDirection: (.7756, -.5171, .3620),
    lightTurn: 210,
    exposure: .95,
    contrast: 1.23,
    saturation: 1.02,
    edge: 4.3,
    table: -.4,
    from: (.75, .37, .09, .82),
    to: (.75, .34, .07, .86),
    check: (.6, .02, .015, .8),
    selected: (.9, .25, .01, .86),
    target: (.01, .025, .2, .94),
    hint: (.004, .11, .07, .95),
    arrow: (.004, .11, .07, .9),
    threat: (.42, .012, .01, .9),
  );

  static const quarry = BoardLook(
    folder: 'quarry',
    sunColour: (1, .880, .716),
    sunLux: 73900,
    sunDirection: (.7625, -.4575, .4575),
    lightTurn: 240,
    exposure: .94,
    contrast: 1.27,
    saturation: 1,
    distance: 37,
    edge: 4.6,
    table: -.812,
    from: (.44, .12, .015, .84),
    to: (.44, .11, .01, .88),
    check: (.5, .012, .01, .84),
    selected: (.62, .29, .04, .86),
    target: (1.5, 1.25, .8, .85),
    hint: (.008, .09, .34, .94),
    arrow: (.008, .09, .34, .88),
    threat: (.4, .01, .008, .9),
  );
}

/// A piece on the board or on the table, with the three things that draw it. They are missing when a position has more
/// pieces of a kind than board.glb. That cannot happen in a real game; the piece is then only not seen.
class _Actor {
  _Actor(this.piece, this.square, this.body, this.blob, this.shade);
  final Piece piece;

  /// Means nothing on the table.
  Square square;
  final ThermionEntity? body, blob, shade;
  Vector3 at = Vector3.zero();

  /// A small extra turn, for pieces on the table.
  double turn = 0;
}

class _Move {
  _Move(
    this.actor,
    this.goal, {
    this.turn = 0,
    this.seconds = .28,
    this.lift = .55,
    double wait = 0,
    this.view,
    this.becomes,
    this.landing,
  }) : from = actor.at.clone(),
       turnFrom = actor.turn,
       t = -wait / seconds;
  final _Actor actor;
  final Vector3 from, goal;
  final double turnFrom, turn, seconds, lift;

  /// The position this move leads to.
  final BoardView? view;
  final Piece? becomes;
  final BoardLanding? landing;

  /// 0 to 1; below 0 it still waits.
  double t;
}

/// The checkmated king tipping over in the direction [x], [z], or standing up again.
class _Fall {
  _Fall(this.king, this.x, this.z);
  final _Actor king;
  final double x, z;
  double t = 0, down = 0;
  bool rising = false;

  bool get moving => rising || t < 1;

  void advance(double dt) {
    if (rising) {
      down *= math.exp(-dt * 12);
      if (down < .005) down = 0;
    } else {
      t = math.min(1, t + dt / .9);
      down = fallCurve(t);
    }
  }
}

/// A flat coloured shape on the board.
class _Mark {
  _Mark(this.quad);
  final ThermionAsset quad;
}

class Board3DEngine with WidgetsBindingObserver {
  Board3DEngine._(this.look, this.viewer, this.camera, this._asset);

  static const _pool = {Role.king: 1, Role.queen: 9, Role.rook: 10, Role.bishop: 10, Role.knight: 10, Role.pawn: 8};
  static const _restElevation = 52.0, _flatElevation = 88.5, _maxAzimuth = 25.0;

  /// How much closer the camera comes at checkmate.
  static const _closer = .055;
  static const fovY = 35.0, near = 5.0, far = 90.0;

  final BoardLook look;
  final ThermionViewer viewer;
  final Camera camera;
  final ThermionAsset _asset;
  ColorGrading? _grading;
  final _marks = <_Mark>[];
  final _materials = <MaterialInstance>[];
  late final _Mark _selected, _from, _to, _check, _hint;
  late final List<_Mark> _dots, _rings;

  /// Shaft and head of each arrow. A threat is red.
  late final List<(_Mark, _Mark)> _arrows, _threats;
  final _bodies = <Piece, List<ThermionEntity>>{};
  final _blobs = <ThermionEntity>[];
  final _shades = <String, List<ThermionEntity>>{};
  ThermionEntity? _sun;

  /// [Board3D] listens to it: another quality is another picture size.
  final qualityNow = ValueNotifier(BoardQuality.medium);
  BoardQuality get quality => qualityNow.value;

  BoardView? _view;
  final _actors = <_Actor>[];
  final _moves = <_Move>[];
  _Actor? _held;

  /// The captured pieces of each side, in the order they stand on the table.
  final _captured = {for (final side in Side.values) side: <_Actor>[]};
  _Fall? _fall;

  /// Everything jumps to its place, for people who turned animations off.
  bool reduceMotion = false;

  double _azimuth = 0, _elevation = _restElevation;

  /// How far the camera is overhead, and how far it has moved in at checkmate.
  final _flat = Glide(.45), _near = Glide(.9);
  Completer<void>? _arrival;
  Timer? _arrivalLimit;
  bool _orbiting = false;
  Size _screen = Size.zero;
  bool _cameraDirty = true, _marksDirty = true;
  final _moved = <_Actor>{};

  /// The parts of board.glb that belong to a piece now.
  final _used = <ThermionEntity>{};
  final _visibility = <ThermionEntity, bool>{};
  void Function(double seconds)? _script;
  double _scriptTime = 0;
  PieceLanded? onLanded;

  int _framesLeft = 0;
  int _fps = 60;
  bool _idle = false, _closed = false;
  final _clock = Stopwatch()..start();
  double _last = 0;

  FilamentApp get _app => FilamentApp.instance!;
  bool get isIdle => _idle;

  /// Fails when it takes longer than 15 seconds.
  static Future<Board3DEngine> open({BoardLook look = BoardLook.window, BoardQuality quality = BoardQuality.medium}) {
    final opening = _open(look, quality);
    return opening.timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        opening.then((e) => e.close()).ignore(); // It may still finish, but nobody waits for it any more.
        throw TimeoutException('The 3D board did not open');
      },
    );
  }

  static Future<Board3DEngine> _open(BoardLook look, BoardQuality quality) async {
    final base = 'packages/board_3d/assets/${look.folder}';
    final making = ThermionFlutterPlugin.createViewer();
    final ThermionViewer viewer;
    try {
      viewer = await making.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      making.then(_discard).ignore();
      rethrow;
    }
    try {
      return await _build(viewer, look, base, quality);
    } on Object {
      unawaited(_discard(viewer)); // Not awaited: on a phone whose graphics hang it would never end.
      rethrow;
    }
  }

  /// Without this a scene that failed half-way would go on asking for frames.
  static Future<void> _discard(ThermionViewer viewer) async {
    ThermionFlutterPlugin.instance.pauseFrameScheduler();
    try {
      await viewer.dispose();
    } on Object catch (e) {
      debugPrint('BOARD3D not cleaned up: $e');
    }
  }

  static Future<Board3DEngine> _build(ThermionViewer viewer, BoardLook look, String base, BoardQuality quality) async {
    final asset = await viewer.loadGltf('$base/board.glb');
    final e = Board3DEngine._(look, viewer, await viewer.getActiveCamera(), asset);
    await viewer.loadIbl('$base/light.ktx', intensity: 32700);
    await viewer.rotateIbl(Matrix3.rotationY(look.lightTurn * math.pi / 180));
    await viewer.setPostProcessing(true);
    final mapper = await ToneMapper.agx(e._app);
    final builder = await viewer.view.createColorGradingBuilder();
    e._grading = await builder
        .toneMapper(mapper)
        .exposure(look.exposure)
        .contrast(look.contrast)
        .saturation(look.saturation)
        .build();
    await builder.dispose();
    await mapper.dispose();
    await viewer.view.setColorGrading(e._grading);
    await e.camera.setExposure(16, 1 / 125, 100);
    await e._findParts();
    await e._makeMarks();
    await asset.releaseSourceData();
    await e.setQuality(quality);
    WidgetsBinding.instance.addObserver(e);
    await e._app.registerRequestFrameHook(e._onFrame);
    await viewer.setRendering(true);
    e.redraw(5);
    return e;
  }

  Future<void> _findParts() async {
    Future<ThermionEntity> part(String name) async =>
        await _asset.getChildEntity(name) ?? (throw StateError('$name is missing from board.glb'));
    for (final MapEntry(key: role, value: count) in _pool.entries) {
      for (final side in Side.values) {
        final letter = side == Side.white ? role.uppercaseLetter : role.letter;
        _bodies[Piece(color: side, role: role)] = [for (var i = 0; i < count; i++) await part('$letter$i')];
      }
    }
    for (var i = 0; i < 32; i++) {
      _blobs.add(await part('blob$i'));
    }
    for (final MapEntry(key: shape, value: count) in {
      'K': 2,
      'Q': 18,
      'R': 20,
      'P': 16,
      'N': 10,
      'n': 10,
      'B': 10,
      'b': 10,
    }.entries) {
      _shades[shape] = [for (var i = 0; i < count; i++) await part('shade$shape$i')];
    }
    for (final e in [..._bodies.values.expand((v) => v), ..._blobs, ..._shades.values.expand((v) => v)]) {
      _show(e, false);
    }
  }

  // ---- marks ----

  static Geometry _shape(List<(double, double)> points, List<int> triangles) => Geometry(
    Float32List.fromList([
      for (final (x, z) in points) ...[x, 0.0, z],
    ]),
    triangles,
    normals: Float32List.fromList([
      for (final _ in points) ...[0.0, 1.0, 0.0],
    ]),
  );

  static Geometry _square(double half) =>
      _shape([(-half, half), (half, half), (half, -half), (-half, -half)], [0, 1, 2, 0, 2, 3]);

  static Geometry _disc(double inner, double outer) {
    const n = 40;
    return _shape(
      [
        for (var i = 0; i < n; i++)
          for (final r in [inner, outer]) (r * math.cos(2 * math.pi * i / n), -r * math.sin(2 * math.pi * i / n)),
      ],
      [
        for (var i = 0; i < n; i++)
          for (final k in [0, 1, 3, 0, 3, 2]) (i * 2 + k) % (n * 2),
      ],
    );
  }

  Future<void> _makeMarks() async {
    Future<MaterialInstance> colour(MarkColour c) async {
      final (r, g, b, a) = c;
      final m = await _app.createUbershaderMaterialInstance(unlit: true, alphaMode: AlphaMode.BLEND);
      await m.setParameterFloat4('baseColorFactor', r, g, b, a);
      await m.setDepthWriteEnabled(false);
      _materials.add(m);
      return m;
    }

    Future<_Mark> make(Geometry g, MaterialInstance m, int priority) async {
      final quad = await viewer.createGeometry(g, materialInstances: [m]);
      await _app.renderableManager.setPriority(quad.entity, priority);
      final mark = _Mark(quad);
      _marks.add(mark);
      _show(quad.entity, false);
      return mark;
    }

    final target = await colour(look.target);
    _from = await make(_square(.4925), await colour(look.from), 3);
    _to = await make(_square(.4925), await colour(look.to), 3);
    _check = await make(_square(.4925), await colour(look.check), 3);
    _selected = await make(_square(.4925), await colour(look.selected), 3);
    _hint = await make(_disc(.36, .47), await colour(look.hint), 5);
    _dots = [for (var i = 0; i < 28; i++) await make(_disc(0, .13), target, 4)];
    _rings = [for (var i = 0; i < 12; i++) await make(_disc(.4, .475), target, 4)];
    Future<(_Mark, _Mark)> arrow(MaterialInstance m) async => (
      await make(_shape([(0, .09), (1, .09), (1, -.09), (0, -.09)], [0, 1, 2, 0, 2, 3]), m, 5),
      await make(_shape([(0, .24), (.42, 0), (0, -.24)], [0, 1, 2]), m, 5),
    );
    final best = await colour(look.arrow), threat = await colour(look.threat);
    _arrows = [for (var i = 0; i < 3; i++) await arrow(best)];
    _threats = [for (var i = 0; i < 2; i++) await arrow(threat)];
  }

  void _put(_Mark m, Square? s) {
    if (s != null) _app.transformManager.setTransform(m.quad.entity, Matrix4.translation(_centre(s)..y = .002));
    _show(m.quad.entity, s != null);
  }

  void _placeMarks() {
    final v = _view;
    if (v == null) return;
    final board = v.position.board, last = v.lastMove;
    _put(_from, last?.from);
    // After castling the move is written as "king takes rook"; mark where the king stands.
    _put(_to, last == null ? null : _landedOn(v, last));
    _put(_check, v.checkedKing);
    _put(_selected, v.selected);
    _put(_hint, v.hint);
    final targets = v.showTargets ? v.targets.squares.toList() : const <Square>[];
    final takes = [
      for (final s in targets)
        if (board.pieceAt(s) != null) s,
    ];
    final free = [
      for (final s in targets)
        if (board.pieceAt(s) == null) s,
    ];
    for (var i = 0; i < _dots.length; i++) {
      _put(_dots[i], i < free.length ? free[i] : null);
    }
    for (var i = 0; i < _rings.length; i++) {
      _put(_rings[i], i < takes.length ? takes[i] : null);
    }
    bool threat(BoardArrow a) => a.kind == ArrowKind.threat;
    _point(_arrows, [
      for (final a in v.arrows)
        if (!threat(a)) a,
    ]);
    _point(_threats, [...v.arrows.where(threat)]);
  }

  void _point(List<(_Mark, _Mark)> marks, List<BoardArrow> arrows) {
    for (final (i, (shaft, head)) in marks.indexed) {
      final a = i < arrows.length ? arrows[i] : null;
      if (a != null) {
        final from = _centre(a.from), to = _centre(a.to), d = to - from, length = d.length;
        final turn = Matrix4.rotationY(math.atan2(-d.z, d.x)), u = d.normalized();
        Matrix4 at(Vector3 p) => Matrix4.translation(p..y = .004) * turn;
        _app.transformManager.setTransform(
          shaft.quad.entity,
          at(from + u * .2)..scaleByDouble(math.max(.05, length - .62), 1, 1, 1),
        );
        _app.transformManager.setTransform(head.quad.entity, at(from + u * (length - .42)));
      }
      _show(shaft.quad.entity, a != null);
      _show(head.quad.entity, a != null);
    }
  }

  static Square _landedOn(BoardView v, NormalMove last) {
    final piece = v.position.board.pieceAt(last.to);
    if (piece != null && piece.color != v.position.turn) return last.to;
    return Square.fromCoords(last.to.file > last.from.file ? chess.File.g : chess.File.c, last.from.rank);
  }

  // ---- showing a position ----

  /// Shows [next]. Pieces slide there from wherever they are now. When the move is checkmate, the king then falls.
  void show(BoardView next) {
    if (_closed) return;
    final before = _view;
    _view = next;
    _marksDirty = true;
    if (before == null || before.orientation != next.orientation || !next.animate) {
      _finishMoves();
      final lies = _fall?.rising == false && next.position.board == before?.position.board;
      _setUp(next);
      if (lies) {
        _topple();
        _fall?.advance(double.infinity);
      }
    } else if (before.position.board != next.position.board) {
      _finishMoves();
      _fall?.rising = true;
      _near.to(0);
      _slideTo(next, planChange(_boardShown(), next.position.board, next.lastMove));
    } else {
      // A piece that was dropped but not played, such as a cancelled promotion, goes home.
      for (final a in _actors) {
        final home = _centre(a.square);
        if (!identical(a, _held) && a.at.distanceTo(home) > .01 && !_isMoving(a)) _moves.add(_Move(a, home));
      }
    }
    redraw();
  }

  Board _boardShown() {
    var b = Board.empty;
    for (final a in _actors) {
      b = b.setPieceAt(a.square, a.piece);
    }
    return b;
  }

  bool _isMoving(_Actor a) => _moves.any((m) => identical(m.actor, a));

  void _setUp(BoardView v) {
    _held = null;
    _near.to(0);
    for (final all in [_actors, ..._captured.values]) {
      all.forEach(_hide);
      all.clear();
    }
    for (final (square, piece) in v.position.board.pieces) {
      _add(piece, square);
    }
    for (final side in Side.values) {
      _arrangeCaptured(v, side);
    }
  }

  void _slideTo(BoardView v, BoardChange change) {
    _Actor on(Square s) => _actors.firstWhere((a) => a.square == s);
    final gone = [for (final s in change.removed) on(s)];
    final movers = [for (final s in change.slides) on(s.from)];
    final last = v.lastMove, isCapture = gone.isNotEmpty;
    for (var i = 0; i < change.slides.length; i++) {
      final s = change.slides[i], isTheMove = i == 0 && last != null && s.from == last.from;
      _moves.add(
        _Move(
          movers[i]..square = s.to,
          _centre(s.to),
          view: v,
          becomes: s.becomes,
          landing: isTheMove ? BoardLanding(move: last, capture: isCapture, check: v.position.isCheck) : null,
        ),
      );
    }
    _held = null;
    _actors.removeWhere(gone.contains);
    final back = [...change.added];
    for (final side in Side.values) {
      // A promoting pawn is still on the board. Its side of the table changes when it lands.
      if (change.slides.any((s) => s.becomes?.color == side)) continue;
      _arrangeCaptured(v, side, gone: gone, back: back, wait: movers.isEmpty ? 0 : .1);
    }
    gone.forEach(_hide);
    for (final s in back) {
      _add(v.position.board.pieceAt(s)!, s);
    }
  }

  /// Makes the captured pieces of [side] fit the position. They come from [gone], the pieces that just left the board,
  /// and return to [back], the squares that are to be filled. What is used is taken out of those lists.
  void _arrangeCaptured(BoardView v, Side side, {List<_Actor>? gone, List<Square>? back, double wait = 0}) {
    final board = v.position.board, old = _captured[side]!;
    final plan = keepPlaces([for (final a in old) a.piece.role], capturedRoles(board, side, start: v.start));
    final staying = {for (final p in plan) p.from};
    for (final (i, a) in old.indexed) {
      if (staying.contains(i)) continue;
      final square = back?.where((s) => board.pieceAt(s) == a.piece).firstOrNull;
      if (square == null) {
        _hide(a);
      } else {
        back!.remove(square);
        _actors.add(a..square = square);
        _moves.add(_Move(a, _centre(square), seconds: .35, lift: 1.8));
      }
    }
    _captured[side] = [
      for (final (i, p) in plan.indexed)
        _placeCaptured(
          Piece(color: side, role: p.role),
          i,
          shown: p.from == null ? null : old[p.from!],
          gone: gone,
          wait: wait,
        ),
    ];
  }

  _Actor _placeCaptured(Piece piece, int index, {_Actor? shown, List<_Actor>? gone, double wait = 0}) {
    final spot = capturedSpot(index, far: _isNear(piece)), at = Vector3(spot.x, look.table, spot.z);
    if (shown != null) {
      if (shown.at.distanceTo(at) > .01) {
        _moves.add(_Move(shown, at, turn: spot.turn, seconds: .35, lift: .15));
      }
      return shown;
    }
    // A captured queen that was once a pawn goes back to being a pawn.
    final own = gone?.where((a) => a.piece.color == piece.color);
    final from = own?.where((a) => a.piece == piece).firstOrNull ?? own?.firstOrNull;
    var a = from;
    if (from != null) gone!.remove(from);
    if (a == null || a.piece != piece) {
      if (from != null) _hide(from);
      a = _make(piece);
      _moveTo(a, from?.at ?? at);
      if (from == null) a.turn = spot.turn;
    }
    if (from != null) _moves.add(_Move(a, at, turn: spot.turn, seconds: .35, lift: 1.8, wait: wait));
    return a;
  }

  /// Puts every moving piece down now, so the next change starts from a settled board.
  void _finishMoves() {
    while (_moves.isNotEmpty) {
      _land(_moves.first);
    }
  }

  void _land(_Move m) {
    _moves.remove(m);
    if (m.becomes case final piece?) {
      _actors.remove(m.actor);
      _hide(m.actor);
      _add(piece, m.actor.square);
      _arrangeCaptured(m.view!, piece.color);
    } else {
      m.actor.turn = m.turn;
      _moveTo(m.actor, m.goal);
    }
    if (m.landing case final l?) {
      final now = _view!.position;
      if (now.board == m.view!.position.board && now.isCheckmate) _topple();
      onLanded?.call(l);
    }
  }

  /// Lets the king of the side to move fall over. Only at checkmate.
  void _topple() {
    final p = _view!.position, square = p.board.kingOf(p.turn);
    final king = _actors.where((a) => a.square == square).firstOrNull;
    if (king == null) return;
    final d = fallDirection(p.board, king.square), flip = _view!.orientation == Side.black ? -1 : 1;
    _fall = _Fall(king, d.x * flip, d.z * flip);
    _showParts(king);
    if (!reduceMotion) _near.to(1);
  }

  /// Ends the fall of the king at once. False when there is nothing to end, so the tap means a square.
  bool skipEnding() {
    final f = _fall;
    if (f == null || f.rising || !f.moving) return false;
    f.advance(double.infinity);
    _moved.add(f.king);
    _near.finish();
    _cameraDirty = true;
    redraw();
    return true;
  }

  _Actor _make(Piece piece, [Square square = Square.a1]) {
    ThermionEntity? free(List<ThermionEntity> pool) => pool.where((e) => !_used.contains(e)).firstOrNull;
    final a = _Actor(piece, square, free(_bodies[piece]!), free(_blobs), free(_shades[_shape2(piece)]!));
    _used.addAll([?a.body, ?a.blob, ?a.shade]);
    _showParts(a);
    return a;
  }

  void _add(Piece piece, Square square) {
    final a = _make(piece, square);
    _actors.add(a);
    _moveTo(a, _centre(square));
  }

  void _showParts(_Actor a) {
    _show(a.body, true);
    _show(a.blob, !quality.paintedWood || identical(a, _fall?.king));
    _show(a.shade, quality.paintedWood);
  }

  void _hide(_Actor a) {
    _moved.remove(a);
    if (identical(a, _fall?.king)) _fall = null;
    for (final e in [a.body, a.blob, a.shade]) {
      _show(e, false);
      _used.remove(e);
    }
  }

  bool _isNear(Piece p) => p.color == (_view?.orientation ?? Side.white);

  /// Knights and bishops are not round, so their shadow depends on which way they face.
  String _shape2(Piece p) => switch (p.role) {
    Role.knight => _isNear(p) ? 'N' : 'n',
    Role.bishop => _isNear(p) ? 'B' : 'b',
    _ => p.role.uppercaseLetter,
  };

  double _turn(Piece p) =>
      (_isNear(p) ? 0 : math.pi) +
      switch (p.role) {
        Role.knight => _isNear(p) ? .5 : -.5,
        Role.bishop => -1.2,
        _ => 0,
      };

  /// The middle of a square. The table and the light stay put for both sides; only the pieces change places.
  Vector3 _centre(Square s) {
    final flip = _view?.orientation == Side.black ? -1.0 : 1.0;
    return Vector3((s.file - 3.5) * flip, 0, (3.5 - s.rank) * flip);
  }

  void _moveTo(_Actor a, Vector3 at) {
    a.at = at;
    _moved.add(a);
  }

  void _show(ThermionEntity? e, bool visible) {
    if (e != null) _visibility[e] = visible;
  }

  // ---- quality and speed ----

  Future<void> setQuality(BoardQuality q) async {
    qualityNow.value = q;
    if (_sun case final old?) {
      await viewer.removeLight(old);
      await _app.destroyEntity(old);
    }
    final (red, green, blue) = look.sunColour;
    final (x, y, z) = look.sunDirection;
    final sun = _sun = await viewer.addDirectLight(
      DirectLight.sun(
        color: LinearColor(red, green, blue),
        intensity: look.sunLux,
        castShadows: q.shadow > 0,
        direction: Vector3(x, y, z),
        sunAngularRadius: .8,
      ),
    );
    if (q.shadow > 0) {
      await _app.lightManager.setShadowOptions(sun, ShadowOptions(mapSize: q.shadow, shadowCascades: 1));
    }
    await viewer.setShadowsEnabled(q.shadow > 0);
    await viewer.setShadowType(ShadowType.PCF);
    await viewer.setAntiAliasing(q.msaa, true, false);
    for (final name in ['table', 'board']) {
      _show((await _asset.getChildEntity(name))!, !q.paintedWood);
      _show((await _asset.getChildEntity('${name}_lit'))!, q.paintedWood);
    }
    _actors.forEach(_showParts);
    _captured.values.expand((v) => v).forEach(_showParts);
    if (_fall case final f?) _moved.add(f.king);
    redraw(5);
  }

  /// Pictures per second this phone can show without a limit, from a short sweep of the camera.
  Future<double> measureSpeed({Duration time = const Duration(milliseconds: 1500)}) async {
    final done = <int>[];
    void timings(List<FrameTiming> t) => done.addAll(t.map((f) => f.timestampInMicroseconds(FramePhase.rasterFinish)));
    _fps = 0;
    _script = (s) => _azimuth = 12 * math.sin(s * 1.6);
    redraw();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    SchedulerBinding.instance.addTimingsCallback(timings);
    await Future<void>.delayed(time);
    SchedulerBinding.instance.removeTimingsCallback(timings);
    _script = null;
    _fps = 60;
    redraw();
    return done.length < 3 ? 0 : (done.length - 1) * 1e6 / (done.last - done.first);
  }

  // ---- drawing only when needed ----

  /// Asks for a few frames. One is not enough: the engine may skip a frame while it is behind.
  void redraw([int frames = 3]) {
    if (_closed) return;
    _framesLeft = math.max(_framesLeft, frames);
    if (_idle) {
      _idle = false;
      _last = _clock.elapsedMicroseconds / 1e6;
    }
    _app.setTargetFramerate(_fps);
    ThermionFlutterPlugin.instance.resumeFrameScheduler();
  }

  void _sleep() {
    _idle = true;
    _framesLeft = 0;
    ThermionFlutterPlugin.instance.pauseFrameScheduler();
    _app.setTargetFramerate(1);
  }

  Future<void> _onFrame() async {
    try {
      final now = _clock.elapsedMicroseconds / 1e6, dt = (now - _last).clamp(0.0, .05);
      _last = now;
      final busy = _advance(dt);
      _apply();
      if (!_flat.moving) _arrive();
      if (busy) {
        _framesLeft = 3;
      } else {
        // The engine skips frames while the graphics chip is behind. Let it catch up before the last one,
        // so the final position is certain to be drawn.
        if (_framesLeft <= 1) await _app.flush();
        if (--_framesLeft <= 0) _sleep();
      }
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'board_3d'));
    }
  }

  bool _advance(double dt) {
    var busy = _script != null;
    final step = reduceMotion ? double.infinity : dt;
    if (_script case final run?) {
      _scriptTime += dt;
      run(_scriptTime);
      _cameraDirty = true;
    } else {
      _scriptTime = 0;
      if (!_orbiting && (_azimuth != 0 || _elevation != _restElevation)) {
        final k = 1 - math.exp(-step * 9);
        _azimuth -= _azimuth * k;
        _elevation += (_restElevation - _elevation) * k;
        if (_azimuth.abs() < .02 && (_elevation - _restElevation).abs() < .02) {
          _azimuth = 0;
          _elevation = _restElevation;
        }
        _cameraDirty = busy = true;
      }
    }
    for (final g in [_flat, _near]) {
      if (!g.moving) continue;
      g.advance(step);
      _cameraDirty = busy = true;
    }
    if (_fall case final f? when f.moving) {
      busy = true;
      f.advance(step);
      _moved.add(f.king);
      if (f.rising && f.down == 0) {
        _fall = null;
        _showParts(f.king);
      }
    }
    for (final m in [..._moves]) {
      busy = true;
      m.t = math.min(1, m.t + step / m.seconds);
      if (m.t >= 1) {
        _land(m);
        continue;
      }
      if (m.t <= 0) continue;
      final u = easeInOut(m.t);
      m.actor.turn = m.turnFrom + (m.turn - m.turnFrom) * u;
      _moveTo(m.actor, m.from + (m.goal - m.from) * u + Vector3(0, math.sin(m.t * math.pi) * m.lift, 0));
    }
    return busy;
  }

  void _apply() {
    if (_cameraDirty && !_screen.isEmpty) {
      _cameraDirty = false;
      unawaited(camera.setModelMatrix(_cameraPose()));
    }
    if (_marksDirty) {
      _marksDirty = false;
      _placeMarks();
    }
    _moved.forEach(_placeParts);
    _moved.clear();
    for (final MapEntry(key: e, value: on) in _visibility.entries) {
      unawaited(_app.renderableManager.setLayerMask(e, 0xFF, on ? 1 : 0));
    }
    _visibility.clear();
  }

  void _placeParts(_Actor a) {
    final (sx, sy, sz) = look.sunDirection;
    final p = a.at, onBoard = math.max(p.x.abs(), p.z.abs()) < look.edge;
    final ground = (onBoard ? 0 : look.table) + .004, up = p.y - ground + .004;
    // A lifted piece's shadow slides away along the sun.
    final body = Matrix4.translation(p), blob = Matrix4.translation(Vector3(p.x, ground, p.z));
    final shade = Matrix4.translation(Vector3(p.x - up * sx / sy, ground, p.z - up * sz / sy));
    if (_fall case final f? when identical(f.king, a)) {
      final angle = f.down * lyingAngle, middle = .28 * f.down;
      final (:along, :lift) = tipped(angle);
      body
        ..setTranslationRaw(p.x + f.x * along, p.y + lift, p.z + f.z * along)
        ..rotate(Vector3(f.z, 0, -f.x), angle);
      // A lying king has a long dark spot under it and a short shadow. On painted wood the spot grows from nothing,
      // because there the shadow picture has one of its own.
      final spot = quality.paintedWood ? math.max(.01, f.down) : 1.0;
      blob
        ..setTranslationRaw(p.x + f.x * middle, ground, p.z + f.z * middle)
        ..rotateY(math.atan2(-f.z, f.x))
        ..scaleByDouble(spot * (1 + .5 * f.down), 1, spot * (1 - .25 * f.down), 1);
      shade
        ..leftTranslateByDouble(f.x * middle, 0, f.z * middle, 1)
        ..scaleByDouble(1 - .55 * f.down, 1, 1 - .55 * f.down, 1);
    }
    body.rotateY(_turn(a.piece) + a.turn);
    for (final (e, m) in [(a.body, body), (a.blob, blob), (a.shade, shade)]) {
      if (e != null) _app.transformManager.setTransform(e, m);
    }
  }

  // ---- camera and touch (plain maths, no engine calls) ----

  void resize(Size s) {
    if (s == _screen) return;
    _screen = s;
    _cameraDirty = true;
    redraw(8);
  }

  /// Whether the camera is overhead or on its way there.
  bool get isFlat => _flat.goal == 1;

  /// Raises the camera until the board looks flat, for the change to the 2D board, or lowers it again.
  ///
  /// Completes when the camera has arrived. It may be called again on the way: the camera then turns round, and all
  /// calls complete together when it arrives. So look at [isFlat] before you act on the result.
  Future<void> setFlat(bool flat) {
    _flat.to(flat ? 1 : 0);
    if (_closed || !_flat.moving) return Future.value();
    redraw();
    // No frames are drawn while the board is not on screen. Nobody should wait for that.
    _arrivalLimit?.cancel();
    _arrivalLimit = Timer(const Duration(seconds: 3), () {
      _flat.finish();
      _cameraDirty = true;
      _arrive();
      redraw();
    });
    return (_arrival ??= Completer<void>()).future;
  }

  void _arrive() {
    _arrivalLimit?.cancel();
    _arrival?.complete();
    _arrival = null;
  }

  void startOrbit() => _orbiting = true;

  void orbitBy(double dx, double dy) {
    _azimuth = (_azimuth - dx * .22).clamp(-_maxAzimuth, _maxAzimuth);
    _elevation = (_elevation + dy * .18).clamp(35.0, 80.0);
    _cameraDirty = true;
    redraw();
  }

  void endOrbit() {
    _orbiting = false;
    redraw();
  }

  /// The camera moves back for narrow windows, and closer on tablets and unfolded phones. There the names above and
  /// below the board take a smaller part of the height, so a taller window lets it come closer.
  static double _farther(Size s) {
    final ratio = s.aspectRatio;
    if (ratio < .6) return math.max(1, .45 / ratio);
    return 1 / (1 + math.max(0, math.min((ratio - .6) * 12, .62 - 400 / s.height)));
  }

  Matrix4 _cameraPose({bool resting = false}) {
    // A little above the middle: your own name and buttons need more room than the other player's.
    final f = resting ? 0.0 : _flat.value, rad = math.pi / 180, target = Vector3(0, .1, .6);
    final a = resting ? 0.0 : _azimuth * (1 - f) * rad;
    final e = (resting ? _restElevation : _elevation + (_flatElevation - _elevation) * f) * rad;
    final d = look.distance * _farther(_screen) * (1 - (resting ? 0 : _closer * _near.value * (1 - f)));
    final eye = target + Vector3(math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)) * d;
    return makeViewMatrix(eye, target, Vector3(0, 1, 0))..invert();
  }

  static final _p11 = 1 / math.tan(fovY * math.pi / 360);

  Offset project(Vector3 world, {bool resting = false}) {
    final v = Matrix4.inverted(_cameraPose(resting: resting)).transform3(world.clone());
    final p00 = _p11 / _screen.aspectRatio;
    return Offset((v.x / -v.z * p00 + 1) / 2 * _screen.width, (1 - v.y / -v.z * _p11) / 2 * _screen.height);
  }

  /// Where a square is on screen once the camera has come down, for screen readers.
  Rect rectOf(Square s) {
    final c = _centre(s);
    final p = [
      for (final x in [-.5, .5])
        for (final z in [-.5, .5]) project(c + Vector3(x, 0, z), resting: true),
    ];
    return Rect.fromPoints(p[0], p[3]).expandToInclude(Rect.fromPoints(p[1], p[2]));
  }

  Ray _ray(Offset p) {
    final pose = _cameraPose(), p00 = _p11 / _screen.aspectRatio;
    return Ray.originDirection(
      pose.getTranslation(),
      pose.getRotation().transform(
        Vector3((2 * p.dx / _screen.width - 1) / p00, (1 - 2 * p.dy / _screen.height) / _p11, -1),
      )..normalize(),
    );
  }

  static Vector3 _meets(Ray ray, double height) => ray.at((height - ray.origin.y) / ray.direction.y);

  Square? _groundAt(Offset p) {
    final g = _meets(_ray(p), 0), flip = _view?.orientation == Side.black ? -1.0 : 1.0;
    final f = (g.x * flip + 4).floor(), r = (4 - g.z * flip).floor();
    return f < 0 || f > 7 || r < 0 || r > 7 ? null : Square.fromCoords(chess.File(f), Rank(r));
  }

  Square? _pieceAt(Offset p) {
    final ray = _ray(p);
    Square? hit;
    var best = double.infinity;
    for (final a in _actors) {
      final (h, w) = pieceSize[a.piece.role]!;
      final c = _centre(a.square), s = w * .42;
      final k = ray.intersectsWithAabb3(Aabb3.minMax(c - Vector3(s, 0, s), c + Vector3(s, h, s)));
      if (k != null && k < best) {
        best = k;
        hit = a.square;
      }
    }
    return hit;
  }

  /// The square under [p], whatever stands in front of it.
  Square? groundAt(Offset p) => _groundAt(p);

  Square? squareAt(Offset p) => resolveTap(view: _view!, piece: _pieceAt(p), ground: _groundAt(p));

  // ---- dragging a piece ----

  /// The piece to drag from [p], when the player may move it. With [any] also one of the player's that cannot move now.
  Square? grab(Offset p, {bool any = false}) {
    final view = _view;
    if (view == null || view.legalMoves.isEmpty || _actors.any(_isMoving)) return null;
    final under = [?_pieceAt(p), ?_groundAt(p)];
    final s =
        under.where((s) => view.legalMoves[s]?.isNotEmpty ?? false).firstOrNull ??
        (any ? under.where((s) => view.position.board.sideAt(s) == view.position.turn).firstOrNull : null);
    if (s != null) _held = _actors.firstWhere((a) => a.square == s);
    return s;
  }

  void dragTo(Offset p) {
    final a = _held;
    if (a == null) return;
    // Held a little above the finger's square, so that it stays visible.
    final g = _meets(_ray(p), 0);
    _moveTo(a, Vector3(g.x.clamp(-4.6, 4.6), .45, g.z.clamp(-4.6, 4.6)));
    redraw();
  }

  /// Ends the drag. Returns the square when it is a legal target; otherwise the piece glides home.
  Square? drop(Offset? p) {
    final a = _held;
    _held = null;
    if (a == null) return null;
    final to = p == null ? null : _groundAt(p);
    if (to != null && (_view!.legalMoves[a.square]?.has(to) ?? false)) return to;
    _moves.add(_Move(a, _centre(a.square)));
    redraw();
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) redraw(8);
  }

  /// Call only after the board has left the screen.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _arrive();
    WidgetsBinding.instance.removeObserver(this);
    await _app.unregisterRequestFrameHook(_onFrame);
    _sleep();
    try {
      await ThermionFlutterPlugin.instance.destroyTextureForView(viewer.view);
    } finally {
      await viewer.view.setColorGrading(null);
      for (final m in _marks) {
        await viewer.destroyAsset(m.quad);
      }
      for (final m in _materials) {
        await m.destroy();
      }
      await viewer.dispose();
      await ThermionFlutterPlugin.instance.onViewerDisposed(viewer.view);
      await _grading?.dispose();
    }
  }
}
