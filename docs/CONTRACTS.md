# How the parts fit together

Every part is its own package and is used by `apps/mobile` through a path dependency. Moves, squares, sides and
positions are always `dartchess` 0.15.1 types (`Move`, `NormalMove`, `Square`, `Side`, `Role`, `Position`).
Standard chess only. Dart SDK `^3.14.4`. No package other than those named below without a written reason.

| Package | Kind | Depends on |
|---|---|---|
| `packages/chess_core` | pure Dart | dartchess |
| `packages/chess_engine` | Flutter | dartchess, multistockfish 0.7.1, lc0 0.1.0, path_provider |
| `packages/review_core` | pure Dart | dartchess, chess_core |
| `packages/board_api` | Flutter, no plugins | dartchess |
| `packages/board_2d` | Flutter | board_api, flutter_svg 2.5.1 |
| `packages/board_3d` | Flutter | board_api, thermion_flutter 0.8.0 (exact) |
| `packages/online_client` | pure Dart | dartchess, chess_core, web_socket_channel 3.0.3 |
| `server` | TypeScript, Cloudflare Workers | chessops 0.15.2 |

## chess_core
```dart
enum GameEnd { checkmate, stalemate, resignation, timeout, timeoutDraw, agreement, threefold, fivefold, fiftyMoves,
  seventyFiveMoves, insufficientMaterial, abandoned }
class GameResult { final Side? winner; final GameEnd end; }          // winner null = draw
class PlayedMove { final Move move; final String san; final Position after; final Duration? clockAfter; }
class ChessGame {                                                     // immutable; every change returns a new game
  factory ChessGame.start({TimeControl? time, String? startFen});
  Position get position; Side get turn; List<PlayedMove> get moves; GameResult? get result; bool get isOver;
  Position positionAt(int ply);                                       // 0 = start
  ChessGame play(Move move, {DateTime? now});                         // throws IllegalMove; normalises king-takes-rook castling
  ChessGame undo([int plies = 1]);
  ChessGame resign(Side side); ChessGame agreeDraw(); ChessGame claimDraw();
  bool get canClaimDraw;                                              // threefold or fifty moves
  ChessGame flag(Side side);                                          // draw if the other side cannot mate
  Map<String, Object?> toJson(); factory ChessGame.fromJson(Map<String, Object?> json);
  String toPgn({Map<String, String> tags}); factory ChessGame.fromPgn(String pgn);
}
class TimeControl { final Duration initial, increment; }
class ChessClock { /* pure state: remaining per side, running side, startedAt. Takes `now` as an argument, never reads the time itself */ }
```
Automatic: checkmate, stalemate, insufficient material, fivefold, 75 moves. Claimed: threefold, 50 moves.
Rule and clock cases live in `test_vectors/*.json`, and are run by both Dart and TypeScript.

## chess_engine
```dart
enum OpponentLevel { beginner, casual, club, strongClub, expert, maximum }
abstract interface class ChessOpponent { Future<Move> chooseMove(ChessPositionRequest r); Future<void> stop(); Future<void> dispose(); }
class ChessPositionRequest { final String startFen; final List<String> uciMoves; final OpponentLevel level; }
class Evaluation { final int? centipawns; final int? mateIn; }       // always from White's side
class AnalysisLine { final Evaluation eval; final List<Move> pv; final int depth; }
abstract interface class ChessAnalyst { Stream<List<AnalysisLine>> analyse(String startFen, List<String> uciMoves, {int lines = 1, int? depth, Duration? time}); Future<void> stop(); Future<void> dispose(); }
class EngineOpponent implements ChessOpponent; class EngineAnalyst implements ChessAnalyst;
```

## review_core
```dart
enum MoveLabel { best, good, inaccuracy, mistake, blunder, forced, book }
class ReviewedMove { final int ply; final MoveLabel label; final double winBefore, winAfter, accuracy; final Move? best; final List<Move> bestLine; }
class GameReview { final List<ReviewedMove> moves; final double whiteAccuracy, blackAccuracy; final List<Evaluation-like values> graph; }
```
It takes evaluations as plain numbers, so it does not depend on `chess_engine`.

## board_api
See `packages/board_api/lib/board_api.dart`. Boards only display state and report what the player tried. They never
decide what is legal.

## The 3D board in the app
`game_app` never imports the 3D package, so that its tests run on a PC. The app hands it a `Board3DProvider`
(`packages/game_app/lib/src/services.dart`); the real one is `PhoneBoard3D` in `apps/mobile/lib/board_3d_provider.dart`.
- One engine, one picture: only the page in front shows the board (`_OnScreen`).
- Another look means closing the engine and opening it again. Opening, looks and detail changes go through one queue.
- `opening_3d.json` exists only while a 3D scene opens (at the start or after a change of look) and until its first picture
  has been drawn. If it is still there at the next start, the phone may have frozen, and the app uses 2D. `left` means that
  the player left the app at that moment: that only counts the second time in a row (`tries`).
- `testing_3d.json` exists only during the speed test and names the detail that is safe. If it is still there at the next
  start, the app uses that detail. `left` and `tries` work the same way.
- On Android one Flutter engine lives as long as the process. A new window uses the same one (`MainActivity.kt`).
- Captured pieces stand on the table in 3D and are drawn beside the names in 2D.

## Friend games
A game starts, and White's clock runs, as soon as both players are connected. So the app disconnects from an open invite
while it is not on screen, and follows an accepted rematch only when somebody is looking.

## Rules for everyone
- Original code and artwork only. Nothing copied from Lichess or other GPL sources; published formulas are fine.
- Plain, warm English in anything a player can read.
- Tests must be able to fail: check real behaviour, not that a constructor works.
- Shared PC, little spare memory: no Gradle or APK builds, no phones or adb, one test process at a time.
- No commits, pushes, deploys, accounts or publishing. No downloads except the exact packages named here.
