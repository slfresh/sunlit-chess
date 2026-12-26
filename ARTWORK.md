# Artwork

The code of Sunlit Chess is under the GNU General Public License, version 3 (`LICENSE`). The artwork is not.

## The artwork of Sunlit Chess

Copyright 2026 the Sunlit Chess author. All rights reserved, with one exception.

**Everybody may copy the artwork and pass it on unchanged together with the app or its source code, and may build the
app with it.** This costs nothing and needs no permission. Everything else needs the permission of the author.

| What | Where |
|---|---|
| The name Sunlit Chess | everywhere |
| Logo and app icon | `apps/mobile/assets/icon/`, the icon folders in `apps/mobile/android/` and `apps/mobile/ios/` |
| Pieces and boards in 3D | `packages/board_3d/assets/` |
| Pieces and boards in 2D | `packages/board_2d/assets/`, and the colours and patterns of the boards |
| Scenes behind the pages | `packages/game_app/assets/scenes/` |
| Player pictures | `packages/game_app/assets/avatars/` |
| Sounds | `apps/mobile/assets/sound/` |
| Store pictures | `docs/store/pictures/`, if you have that folder |

The programs that draw the player pictures (`tools/avatars`), put the icon together (`tools/icon`) and make the sounds
(`tools/audio`) are code and under the GPL. What they make for this app is artwork.

The 3D pieces and scenes were made in Blender. Those files are kept separately and are not part of the source code. The
app is built from the finished files in the folders above, so nobody needs them for building.

## Free material by others

These parts stay under their own free terms. You may use them without the rest.

**Textures and light by Poly Haven**, CC0 1.0 (https://polyhaven.com/license), used in the scenes and 3D boards:
[granite_tile](https://polyhaven.com/a/granite_tile),
[kloofendal_overcast_puresky](https://polyhaven.com/a/kloofendal_overcast_puresky),
[marble_01](https://polyhaven.com/a/marble_01),
[oak_veneer_01](https://polyhaven.com/a/oak_veneer_01),
[photo_studio_loft_hall](https://polyhaven.com/a/photo_studio_loft_hall),
[rough_linen](https://polyhaven.com/a/rough_linen),
[smoked_walnut_veneer](https://polyhaven.com/a/smoked_walnut_veneer),
[walnut_veneer_02](https://polyhaven.com/a/walnut_veneer_02),
[white_maple_veneer](https://polyhaven.com/a/white_maple_veneer),
[worn_rock_natural_01](https://polyhaven.com/a/worn_rock_natural_01).

**Fonts** Alegreya Sans, Petrona and Saira Condensed, unchanged from https://github.com/google/fonts, SIL Open Font
License 1.1. The licence texts lie beside them in `packages/game_app/assets/fonts/`.

**Puzzles** in `apps/mobile/assets/puzzles/`, chosen from the puzzle collection of Lichess, CC0 1.0:
https://database.lichess.org/ (file of 2026-12-01). `tools/puzzles/build.mjs` makes them.
