import 'package:flutter/foundation.dart';

import 'store.dart';
import 'theme.dart';

enum BoardMode { threeD, twoD }

/// [system] follows the phone. Which ones there are texts for stands in text/languages.dart.
enum Language { system, en, de, hr, sr }

/// How well this phone draws the 3D board. [auto] until it has been measured.
enum Detail { auto, high, medium, low }

@immutable
class Settings {
  const Settings({
    this.language = Language.system,
    this.look = Look.window,
    this.board = BoardMode.threeD,
    this.detail = Detail.auto,
    this.measured,
    this.sound = true,
    this.vibration = true,
    this.coordinates = true,
    this.showTargets = true,
    this.alwaysQueen = false,
    this.seenIntro = false,
  });

  final Language language;
  final Look look;
  final BoardMode board;
  final Detail detail;

  /// What the speed check chose, when [detail] is auto.
  final Detail? measured;
  final bool sound, vibration, coordinates, showTargets, alwaysQueen, seenIntro;

  Settings copyWith({
    Language? language,
    Look? look,
    BoardMode? board,
    Detail? detail,
    Detail? measured,
    bool? sound,
    bool? vibration,
    bool? coordinates,
    bool? showTargets,
    bool? alwaysQueen,
    bool? seenIntro,
  }) => Settings(
    language: language ?? this.language,
    look: look ?? this.look,
    board: board ?? this.board,
    detail: detail ?? this.detail,
    measured: measured ?? this.measured,
    sound: sound ?? this.sound,
    vibration: vibration ?? this.vibration,
    coordinates: coordinates ?? this.coordinates,
    showTargets: showTargets ?? this.showTargets,
    alwaysQueen: alwaysQueen ?? this.alwaysQueen,
    seenIntro: seenIntro ?? this.seenIntro,
  );

  Map<String, Object?> toJson() => {
    'language': language.name,
    'look': look.name,
    'board': board.name,
    'detail': detail.name,
    'speed': measured?.name,
    'sound': sound,
    'vibration': vibration,
    'coordinates': coordinates,
    'showTargets': showTargets,
    'alwaysQueen': alwaysQueen,
    'seenIntro': seenIntro,
  };

  /// Unknown or damaged values fall back to the defaults.
  factory Settings.fromJson(Map<String, Object?>? j) {
    const d = Settings();
    if (j == null) return d;
    bool flag(String k, bool fallback) => j[k] is bool ? j[k]! as bool : fallback;
    return Settings(
      language: Language.values.asNameMap()[j['language']] ?? d.language,
      look: Look.values.asNameMap()[j['look']] ?? d.look,
      board: BoardMode.values.asNameMap()[j['board']] ?? d.board,
      detail: Detail.values.asNameMap()[j['detail']] ?? d.detail,
      // Not 'measured', the name used before: the older test was wrong for some phones, so they are measured again.
      measured: Detail.values.asNameMap()[j['speed']],
      sound: flag('sound', d.sound),
      vibration: flag('vibration', d.vibration),
      coordinates: flag('coordinates', d.coordinates),
      showTargets: flag('showTargets', d.showTargets),
      alwaysQueen: flag('alwaysQueen', d.alwaysQueen),
      seenIntro: flag('seenIntro', d.seenIntro),
    );
  }
}

class SettingsController extends ValueNotifier<Settings> {
  SettingsController(this._store, super.value);
  final JsonStore _store;

  static Future<SettingsController> load(JsonStore store) async =>
      SettingsController(store, Settings.fromJson(await store.read('settings')));

  void change(Settings Function(Settings s) edit) {
    value = edit(value);
    _store.write('settings', value.toJson()).ignore();
  }
}
