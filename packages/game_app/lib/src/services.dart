import 'package:board_api/board_api.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:online_client/online_client.dart';

import 'feedback.dart';
import 'game_controller.dart';
import 'online.dart';
import 'puzzles.dart';
import 'school/school_library.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';

/// The name players see. It also stands in the Android manifest, in Info.plist and in server/src/pages.ts.
const appName = 'Sunlit Chess';

/// The 3D board, provided by the app because it needs a real phone.
abstract interface class Board3DProvider {
  /// False on phones where 3D did not work. Screens then only offer the 2D board.
  ValueNotifier<bool> get available;

  /// The looks that have a 3D scene. With another look the 3D board is shown in window light.
  Set<Look> get looks;

  /// Opens the board ahead of time, so that the first game does not wait for it.
  void warmUp();

  /// Raises the camera until the board looks flat, or lowers it again. False when it was turned round on the way.
  /// A board that comes on screen lowers its camera by itself.
  Future<bool> setFlat(bool flat);

  /// Fills the whole screen behind the game. Shows captured pieces on the table.
  Widget build(
    BoardView view, {
    SquareTapped? onSquareTapped,
    MoveDragged? onMoveDragged,
    MoveDragged? onMoveRefused,
    PieceLanded? onLanded,
  });
}

/// Small things only a phone can do.
abstract interface class Phone {
  /// Opens the phone's own list of apps to send [text] with.
  Future<void> share(String text);

  /// Opens a web page in the browser. False when the phone has none.
  Future<bool> open(Uri page);

  /// Keeps the screen on while somebody is waiting for a move.
  Future<void> keepAwake(bool on);

  /// The link that opened the app, once. Null when there is none.
  Future<Uri?> takeLink();

  /// Called when a link has come while the app was running; [takeLink] has it.
  set onLink(VoidCallback? listener);
}

class NoPhone implements Phone {
  const NoPhone();
  @override
  Future<void> share(String text) async {}
  @override
  Future<bool> open(Uri page) async => false;
  @override
  Future<void> keepAwake(bool on) async {}
  @override
  Future<Uri?> takeLink() async => null;
  @override
  set onLink(VoidCallback? listener) {}
}

class AppServices {
  AppServices({
    required this.store,
    required this.settings,
    required this.opponent,
    required this.analyst,
    this.feedback = const SilentFeedback(),
    this.board3D,
    this.puzzles,
    SchoolLibrary? school,
    this.online,
    this.phone = const NoPhone(),
    this.website,
  }) : library = GameLibrary(store),
       puzzleProgress = PuzzleProgress(store),
       school = school ?? SchoolLibrary(),
       schoolProgress = SchoolProgress(store);

  final JsonStore store;
  final GameLibrary library;
  final SettingsController settings;
  final ChessOpponent opponent;
  final ChessAnalyst analyst;
  final FeedbackPlayer feedback;
  final Board3DProvider? board3D;

  /// Null when the app was built without puzzles.
  final PuzzleLibrary? puzzles;
  final PuzzleProgress puzzleProgress;
  final SchoolLibrary school;
  final SchoolProgress schoolProgress;

  /// Null when the app was built without a game server.
  final OnlineAccount? online;
  final Phone phone;

  /// Our game server's address. It has the pages /privacy, /source and /delete. Null without a server.
  final Uri? website;
  final _watched = <Object>{};

  /// Puts a finished friend game under past games, once: deleted stays deleted.
  Future<void> keepFriendGame(GameSnapshot g, DateTime started) async {
    final saved = savedFriendGame(g, started);
    if (saved == null || g.moves.isEmpty || online!.keptSince(g.gameId) != null) return;
    await library.keep(saved);
    await online!.markKept(g.gameId, started);
  }

  /// Keeps the screen on while at least one page wants it. Pages overlap while one slides over the other.
  void keepAwake(Object page, bool on) {
    final before = _watched.isNotEmpty;
    on ? _watched.add(page) : _watched.remove(page);
    if (_watched.isNotEmpty != before) phone.keepAwake(!before).ignore();
  }
}
