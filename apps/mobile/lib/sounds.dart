import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:gaimon/gaimon.dart';
import 'package:game_app/game_app.dart';

/// Sounds and vibration at the moment they are asked for. Without a working speaker the game goes on in silence.
class PhoneFeedback implements FeedbackPlayer {
  PhoneFeedback(this._settings) {
    _settings.addListener(_update);
    _life = AppLifecycleListener(onHide: () => _seen(false), onShow: () => _seen(true));
  }
  late final AppLifecycleListener _life;
  final ValueListenable<Settings> _settings;
  final _sounds = <Cue, List<AudioSource>>{};
  final _random = Random();
  final _last = <Cue, int>{};
  Future<void> _work = Future.value();
  bool _visible = true, _open = false;

  static const _files = {
    Cue.move: ['move_1.wav', 'move_2.wav', 'move_3.wav'],
    Cue.capture: ['capture_1.wav', 'capture_2.wav'],
    Cue.check: ['check.wav'],
    Cue.castle: ['castle.wav'],
    Cue.promote: ['promote.wav'],
    Cue.start: ['game_start.wav'],
    Cue.win: ['win.ogg'],
    Cue.draw: ['draw.wav'],
    Cue.lose: ['lose.ogg'],
    Cue.lowTime: ['low_time.wav'],
    Cue.illegal: ['illegal.wav'],
    Cue.puzzleRight: ['puzzle_right.wav'],
    Cue.puzzleWrong: ['puzzle_wrong.wav'],
  };

  void _seen(bool visible) {
    _visible = visible;
    _update();
  }

  void _update() => unawaited(load());

  /// Opens the speaker only while it can be needed. On Android it would play silence for as long as the app lives.
  Future<void> load() => _work = _work.then((_) async {
    final want = _visible && _settings.value.sound;
    if (want == _open) return;
    _open = want;
    if (want) return _start();
    _sounds.clear();
    try {
      await SoLoud.instance.deinitAsync();
    } on Exception catch (e) {
      debugPrint('Sound did not stop: $e');
    }
  });

  void dispose() {
    _settings.removeListener(_update);
    _life.dispose();
  }

  Future<void> _start() async {
    try {
      await SoLoud.instance.init(bufferSize: 512, channels: Channels.mono, sampleRate: 48000);
      for (final MapEntry(key: cue, value: files) in _files.entries) {
        _sounds[cue] = [for (final f in files) await SoLoud.instance.loadAsset('assets/sound/$f')];
      }
    } on Exception catch (e) {
      debugPrint('No sound: $e');
    }
  }

  @override
  void play(Cue cue) {
    final s = _settings.value;
    if (s.vibration) _vibrate(cue);
    final takes = _sounds[cue];
    if (!s.sound || takes == null) return;
    // Never the same take twice in a row.
    var i = _random.nextInt(takes.length);
    if (takes.length > 1 && i == _last[cue]) i = (i + 1) % takes.length;
    _last[cue] = i;
    try {
      SoLoud.instance.play(takes[i]);
    } on Exception catch (e) {
      debugPrint('No sound: $e');
    }
  }

  void _vibrate(Cue cue) => switch (cue) {
    Cue.move || Cue.castle => Gaimon.light(),
    Cue.capture || Cue.promote => Gaimon.medium(),
    Cue.check => Gaimon.heavy(),
    Cue.win || Cue.puzzleRight => Gaimon.success(),
    Cue.lose || Cue.lowTime || Cue.puzzleWrong => Gaimon.warning(),
    Cue.start || Cue.draw || Cue.illegal => Gaimon.selection(),
  };
}
