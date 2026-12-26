import 'package:flutter/widgets.dart';

/// What the squares are made of.
enum BoardSurface { wood, glaze, stone }

/// The six colours of one side's pieces, from the lit part to the outline.
@immutable
class PieceColors {
  const PieceColors({
    required this.light,
    required this.body,
    required this.shade,
    required this.edge,
    required this.line,
    required this.rim,
  });

  final Color light, body, shade;

  /// The outline, the engraved lines, and the thin rim that lifts the piece off a square of its own colour.
  final Color edge, line, rim;

  List<Color> get all => [light, body, shade, edge, line, rim];
}

@immutable
class BoardTheme2D {
  const BoardTheme2D({
    required this.id,
    required this.name,
    required this.surface,
    required this.lightSquare,
    required this.darkSquare,
    required this.seam,
    required this.whitePieces,
    required this.blackPieces,
    required this.lastMove,
    required this.selection,
    required this.mark,
    required this.markEdge,
    required this.check,
    required this.hint,
    required this.bestArrow,
    required this.playedArrow,
    required this.threatArrow,
  });

  final String id, name;
  final BoardSurface surface;
  final Color lightSquare, darkSquare, seam;
  final PieceColors whitePieces, blackPieces;
  final Color lastMove, selection;

  /// Legal move dots and capture rings: a dark mark with a light edge shows on every square.
  final Color mark, markEdge;
  final Color check, hint;
  final Color bestArrow, playedArrow, threatArrow;

  /// Walnut and maple in warm afternoon light. The default.
  static const windowLight = BoardTheme2D(
    id: 'window',
    name: 'Window light',
    surface: BoardSurface.wood,
    lightSquare: Color(0xFFE6C592),
    darkSquare: Color(0xFF996B4B),
    seam: Color(0xFF6B4229),
    whitePieces: PieceColors(
      light: Color(0xFFFFF6E2),
      body: Color(0xFFF3DDB4),
      shade: Color(0xFFD3AC74),
      edge: Color(0xFF3B2114),
      line: Color(0xFF7A4E2C),
      rim: Color(0xFFFFF9EC),
    ),
    blackPieces: PieceColors(
      light: Color(0xFF8A4B2E),
      body: Color(0xFF5B2B1A),
      shade: Color(0xFF34150C),
      edge: Color(0xFF1C0A05),
      line: Color(0xFFD9A173),
      rim: Color(0xFFF0D2A8),
    ),
    lastMove: Color(0xFFF2A324),
    selection: Color(0xFFFFD257),
    mark: Color(0xFF2E170C),
    markEdge: Color(0xFFFFF3D9),
    check: Color(0xFFD3261B),
    hint: Color(0xFF07565F),
    bestArrow: Color(0xFF07565F),
    playedArrow: Color(0xFF3B2114),
    threatArrow: Color(0xFFA81A12),
  );

  /// White and cobalt porcelain on glazed tiles.
  static const porcelain = BoardTheme2D(
    id: 'porcelain',
    name: 'Porcelain and ink',
    surface: BoardSurface.glaze,
    lightSquare: Color(0xFFE6DFD0),
    darkSquare: Color(0xFF7392C0),
    seam: Color(0xFFF3EEE3),
    whitePieces: PieceColors(
      light: Color(0xFFFFFFFF),
      body: Color(0xFFF7F5EF),
      shade: Color(0xFFCDD2DC),
      edge: Color(0xFF26376F),
      line: Color(0xFF2B50B0),
      rim: Color(0xFFFFFFFF),
    ),
    blackPieces: PieceColors(
      light: Color(0xFF3F58B0),
      body: Color(0xFF22337F),
      shade: Color(0xFF121C50),
      edge: Color(0xFF0B1238),
      line: Color(0xFFE9EDF8),
      rim: Color(0xFFE3E9F6),
    ),
    lastMove: Color(0xFFF3B65C),
    selection: Color(0xFFF08A1D),
    mark: Color(0xFF14246B),
    markEdge: Color(0xFFFFFFFF),
    check: Color(0xFFCF2A2A),
    hint: Color(0xFF08594A),
    bestArrow: Color(0xFF08594A),
    playedArrow: Color(0xFF14246B),
    threatArrow: Color(0xFFB92323),
  );

  /// Limestone and basalt on slate.
  static const quarry = BoardTheme2D(
    id: 'quarry',
    name: 'Quarry',
    surface: BoardSurface.stone,
    lightSquare: Color(0xFFD9CFC0),
    darkSquare: Color(0xFF5A7270),
    seam: Color(0xFF39494A),
    whitePieces: PieceColors(
      light: Color(0xFFFFF8EA),
      body: Color(0xFFEFE2CB),
      shade: Color(0xFFC6B596),
      edge: Color(0xFF2E2A24),
      line: Color(0xFF80705A),
      rim: Color(0xFFFFFBF2),
    ),
    blackPieces: PieceColors(
      light: Color(0xFF4A5355),
      body: Color(0xFF23292B),
      shade: Color(0xFF0E1213),
      edge: Color(0xFF050708),
      line: Color(0xFFB9C4C3),
      rim: Color(0xFFD5DEDC),
    ),
    lastMove: Color(0xFFEA8439),
    selection: Color(0xFFFFB45A),
    mark: Color(0xFF172123),
    markEdge: Color(0xFFFFF8EA),
    check: Color(0xFFC81E1E),
    hint: Color(0xFF164A89),
    bestArrow: Color(0xFF164A89),
    playedArrow: Color(0xFF172123),
    threatArrow: Color(0xFF9E1515),
  );

  static const values = [windowLight, porcelain, quarry];
}
