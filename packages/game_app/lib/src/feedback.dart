/// Sounds and vibration, provided by the app. Names match the files in apps/mobile/assets/sound.
enum Cue { move, capture, check, castle, promote, start, win, draw, lose, lowTime, illegal, puzzleRight, puzzleWrong }

abstract interface class FeedbackPlayer {
  void play(Cue cue);
}

class SilentFeedback implements FeedbackPlayer {
  const SilentFeedback();
  @override
  void play(Cue cue) {}
}
