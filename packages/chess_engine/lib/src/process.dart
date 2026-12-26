/// The three engines. At most one of each can run in the app at a time.
enum EngineKind { stockfish, fairy, maia }

/// A running engine that has already answered `uciok`. The only part that differs between a phone and a test.
abstract interface class EngineProcess {
  /// Options known only where the engine is started, such as the path of the network file.
  Map<String, String> get options;

  /// What the engine writes. Ends when the engine ends, for whatever reason.
  Stream<String> get lines;

  /// Throws when the engine can no longer be reached.
  void send(String command);

  /// Safe to call twice, and after the engine has died.
  Future<void> close();
}

typedef EngineStarter = Future<EngineProcess> Function(EngineKind kind);
