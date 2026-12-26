import 'dart:ui' as ui;

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

/// The drawings of one theme's twelve pieces, each on a 100 x 100 square.
class PieceArt {
  PieceArt._(this._pictures);
  final Map<Piece, ui.Picture> _pictures;

  static final _ready = <BoardTheme2D, PieceArt>{};
  static final _loading = <BoardTheme2D, Future<PieceArt>>{};

  /// The art if it is already in memory.
  static PieceArt? of(BoardTheme2D theme) => _ready[theme];

  static Future<PieceArt> load(BoardTheme2D theme) => _loading[theme] ??= _load(theme);

  static Future<PieceArt> _load(BoardTheme2D theme) async {
    try {
      final pictures = <Piece, ui.Picture>{};
      for (final color in Side.values) {
        for (final role in Role.values) {
          final piece = Piece(color: color, role: role);
          pictures[piece] = (await vg.loadPicture(pieceLoader(piece, theme), null)).picture;
        }
      }
      return _ready[theme] = PieceArt._(pictures);
    } catch (_) {
      _loading.remove(theme)?.ignore(); // So that the next board tries again.
      rethrow;
    }
  }

  void paint(Canvas canvas, Piece piece, Offset center, double size) {
    canvas
      ..save()
      ..translate(center.dx - size / 2, center.dy - size / 2)
      ..scale(size / 100)
      ..drawPicture(_pictures[piece]!)
      ..restore();
  }
}

SvgAssetLoader pieceLoader(Piece piece, BoardTheme2D theme) => SvgAssetLoader(
  'assets/pieces/${piece.color == Side.white ? 'w' : 'b'}${piece.role.uppercaseLetter}.svg',
  packageName: 'board_2d',
  colorMapper: _ThemeColors(piece.color == Side.white ? theme.whitePieces : theme.blackPieces, piece.color),
);

/// The files are drawn in the colours of [BoardTheme2D.windowLight]; other themes swap them one for one.
@immutable
class _ThemeColors extends ColorMapper {
  const _ThemeColors(this.colors, this.side);
  final PieceColors colors;
  final Side side;

  @override
  Color substitute(String? id, String elementName, String attributeName, Color color) {
    const drawn = BoardTheme2D.windowLight;
    final i = (side == Side.white ? drawn.whitePieces : drawn.blackPieces).all.indexOf(color);
    return i < 0 ? color : colors.all[i];
  }

  @override
  bool operator ==(Object other) => other is _ThemeColors && other.colors == colors && other.side == side;
  @override
  int get hashCode => Object.hash(colors, side);
}

/// One piece on its own, for the promotion choice and the captured pieces.
class PieceImage extends StatelessWidget {
  const PieceImage({super.key, required this.piece, required this.theme, required this.size});
  final Piece piece;
  final BoardTheme2D theme;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture(
    pieceLoader(Piece(color: piece.color, role: piece.role), theme),
    width: size,
    height: size,
    semanticsLabel: boardWords.pieceName(piece),
  );
}
