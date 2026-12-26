# Sunlit Chess

A free chess app for Android with a real 3D board and a flat 2D board.

- Play against the computer, from beginner to very strong. Works without internet.
- Play a friend over the internet, with an invite link that opens the app.
- Solve puzzles, and look at your games again with a review.
- Learn chess in 63 short lessons. When a move is not allowed, the app says why.
- In English, German, Croatian and Serbian.
- No ads, no tracking, nothing to buy.

The app is written in Flutter. The server for friend games is written in TypeScript.

## Build the app

You need:

- Flutter 3.50.4
- the Android SDK with platform 36, NDK 28.2.13676358 and CMake
- Java 17 or newer (the one in Android Studio works)

A phone needs Android 10 or newer and a 64-bit ARM processor. The 3D board does not run on other processors.

```
cd apps/mobile
flutter pub get
flutter build apk --release --target-platform android-arm64
```

This gives `build/app/outputs/flutter-apk/app-release.apk`. Without a key it is signed with the test key of Android,
which is enough for your own phone. For your own key, make `android/key.properties` with the lines `storeFile`,
`storePassword`, `keyAlias` and `keyPassword`. An app with another key cannot be installed over the one from the store.

This build has no friend games. To have them, name a game server:

```
flutter build apk --release --target-platform android-arm64 --dart-define=CHESS_SERVER=https://chess.example.com
```

`flutter build appbundle` with the same options makes the file for Google Play.

The first build needs internet. It gets the packages, and two finished parts: the Filament libraries for the 3D board and
the network of Stockfish. Both are checked against a fixed SHA-256 number. The table below says where their source is.

## Tests

```
cd packages/game_app && flutter test
```

The same works in `packages/board_2d`, `packages/board_api` and `packages/chess_engine`. In `packages/chess_core`,
`packages/review_core` and `packages/online_client` use `dart test`. The tests of friend games start the server, so run
`npm ci` in `server` first. In `packages/game_app` you can leave them out with `--exclude-tags server`. The 3D board has
no tests on a computer; `apps/mobile/lib/dev/board_check.dart` tries it on a phone.

## The game server

It needs Node.js 26. In `server`:

```
npm ci
npm run check
npm run test:own
npm run local
```

`npm run local` starts it on your computer and keeps nothing. `npm run pack` makes `dist/chess-server.tar.gz` for a Linux
machine; `server/deploy/README.md` explains how to install it. The same code also runs on Cloudflare Workers (`npm test`).

## What is where

| Folder | Content |
|---|---|
| `apps/mobile` | The app itself: start, sounds, the connection to the phone |
| `packages/game_app` | All pages and the course of a game |
| `packages/chess_core` | Rules of a whole game, clocks, saving, PGN |
| `packages/chess_engine` | Computer opponents and analysis |
| `packages/review_core` | Accuracy and move labels for the review |
| `packages/board_api`, `board_2d`, `board_3d` | What a board shows, the flat board, the 3D board |
| `packages/online_client` | Friend games, phone side |
| `server` | Friend games, server side |
| `test_vectors` | Rule and clock cases that the app and the server both have to pass |
| `tools` | Programs that make the puzzles, sounds, player pictures, icon and store files |
| `docs` | `CONTRACTS.md` (how the parts fit together), `PROTOCOL.md` (app and server) |
| `third_party` | Only in the source archive: the chess packages exactly as they are in the app |

## Parts made by others

The exact version of every Dart package is in `apps/mobile/pubspec.lock`, and of every server package in
`server/package-lock.json`. The packages come from https://pub.dev and https://www.npmjs.com, which also keep the source
of each version. The licence texts are in the app under About, All licences;
`packages/game_app/assets/licences/notices.txt` has those that Flutter does not collect by itself.

### Chess

| Part | Version | Licence | Source |
|---|---|---|---|
| dartchess | 0.15.1 | GPL 3 | https://github.com/lichess-org/dartchess |
| multistockfish, with multistockfish_light, multistockfish_chess and multistockfish_variant | 0.7.1, 0.2.1, 0.7.1, 0.5.1 | GPL 3 | https://github.com/lichess-org/dart-multistockfish |
| Stockfish, changed, in multistockfish_light and multistockfish_chess | 19 (`sf_19`) | GPL 3 | https://github.com/official-stockfish/Stockfish, and for the small network [this change](https://github.com/niklasf/Stockfish/commit/81348d3fb4f68bda5c442e7459de78ab00acbc55). The changes are described in `UPDATING.md` of the packages |
| Stockfish network `nn-61e7af4bb97d.nnue` | SHA-256 starts with `61e7af4bb97d` | comes with a GPL 3 package | https://tests.stockfishchess.org/api/nn/nn-61e7af4bb97d.nnue, also in the folder `nnue` of multistockfish_light |
| Fairy-Stockfish, changed, in multistockfish_variant | commit `2b5d9512` | GPL 3 | https://github.com/fairy-stockfish/Fairy-Stockfish |
| lc0 (package) | 0.1.0 | GPL 3 | https://github.com/lichess-org/dart-lc0 |
| Leela Chess Zero, changed, in the package lc0 | 0.32.1 | GPL 3 | https://github.com/LeelaChessZero/lc0. The changes are in `lc0.patch` of the package |
| Eigen, in the package lc0 | 3.4.0 | MPL 2.0 | https://gitlab.com/libeigen/eigen |
| Maia network `maia-1500` | see `packages/chess_engine/assets/NOTICE.md` | GPL 3 | https://github.com/CSSLab/maia-chess |

### 3D board

| Part | Version | Licence | Source |
|---|---|---|---|
| thermion_flutter, thermion_dart | 0.8.0 | Apache 2.0 | https://github.com/nmfisher/thermion/tree/v0.8.0 |
| Filament, changed and built by Thermion | v1.77.2 | Apache 2.0 | https://github.com/google/filament/tree/v1.77.2 **and** the changes in https://github.com/nmfisher/thermion/tree/v0.8.0/scripts (`build_android.sh` and the three `filament-*.patch` files) |
| Inside Filament: Draco, Basis Universal, Vulkan headers | as in Filament v1.77.2 | Apache 2.0 | `third_party` and `libs/bluevk` of Filament |
| Inside Filament: meshoptimizer, cgltf, jsmn, robin-map, SMOL-V, stb_image, SPIR-V headers, Vulkan Memory Allocator | as in Filament v1.77.2 | MIT | `third_party` of Filament |
| Inside Filament: Zstandard, MikkTSpace | as in Filament v1.77.2 | BSD, zlib | `third_party` of Filament |
| Inside Filament: FidelityFX Super Resolution, Snapdragon Game Super Resolution, FXAA, screen-space ray tracing, gamut clipping | as in Filament v1.77.2 | MIT, BSD and the terms of NVIDIA | `filament/src` and `shaders/src` of Filament |

### Sound

| Part | Version | Licence | Source |
|---|---|---|---|
| flutter_soloud | 4.1.7 | MIT | https://github.com/alnitak/flutter_soloud |
| SoLoud, in flutter_soloud | 202002 | zlib | https://github.com/jarikomppa/soloud |
| miniaudio, dr_flac, dr_mp3, dr_wav | 0.11.25, 0.13.2, 0.7.2, 0.14.2 | MIT No Attribution | https://github.com/mackron/miniaudio, https://github.com/mackron/dr_libs |
| Signalsmith Stretch and Linear | as in flutter_soloud | MIT | https://github.com/Signalsmith-Audio |
| PFFFT | as in flutter_soloud | FFTPACK | https://bitbucket.org/jpommier/pffft |
| Opus | commit `c79a9bd` | BSD | https://github.com/xiph/opus |
| Ogg | commit `db5c7a4` | BSD | https://github.com/xiph/ogg |
| Vorbis | commit `84c0236` | BSD | https://github.com/xiph/vorbis |
| FLAC | commit `9547dbc` | BSD | https://github.com/xiph/flac |

### Other packages

| Part | Version | Licence | Source |
|---|---|---|---|
| Flutter and its engine | 3.50.4 | BSD | https://github.com/flutter/flutter |
| material_ui | 1.14.0 | BSD | https://github.com/flutter/packages |
| path_provider | 2.1.7 | BSD | https://github.com/flutter/packages |
| flutter_svg | 2.5.1 | MIT | https://github.com/flutter/packages |
| flutter_secure_storage | 11.2.0 | BSD | https://github.com/mogol/flutter_secure_storage |
| wakelock_plus | 1.8.2 | BSD | https://github.com/fluttercommunity/wakelock_plus |
| web_socket_channel | 3.0.3 | BSD | https://github.com/dart-lang/http |
| gaimon | 1.5.1 | MIT | https://github.com/istornz/Gaimon |

### Android libraries

| Part | Version | Licence | Source |
|---|---|---|---|
| AndroidX | listed in `notices.txt` | Apache 2.0 | https://github.com/androidx/androidx |
| Kotlin standard library | 2.4.20 | Apache 2.0 | https://github.com/JetBrains/kotlin |
| kotlinx.coroutines | 1.7.1 | Apache 2.0 | https://github.com/Kotlin/kotlinx.coroutines |
| Tink, with Protocol Buffers | 1.23.0, 33.6 | Apache 2.0, BSD | https://github.com/tink-crypto/tink-java, https://github.com/protocolbuffers/protobuf |
| Gson | 2.13.2 | Apache 2.0 | https://github.com/google/gson |
| ReLinker | 1.4.5 | Apache 2.0 | https://github.com/KeepSafe/ReLinker |
| Annotations (JSpecify, Error Prone, Guava, JetBrains, JSR 305) | listed in `notices.txt` | Apache 2.0 | addresses in `notices.txt` |

### Server

| Part | Version | Licence | Source |
|---|---|---|---|
| chessops | 0.15.2 | GPL 3 | https://github.com/niklasf/chessops |
| @badrap/result, needed by chessops | 0.3.1 | MIT | https://github.com/badrap/result |
| ws | 8.23.1 | MIT | https://github.com/websockets/ws |

### Pictures, fonts and puzzles

See `ARTWORK.md`.

## Licence

Copyright 2026 the Sunlit Chess author

The code is free software under the GNU General Public License, version 3 only. The text is in `LICENSE`. It comes
without any warranty.

The name, the logo and the artwork are not part of that licence. You may pass them on unchanged together with the app or
its source code, and build the app with them. `ARTWORK.md` has the details.
