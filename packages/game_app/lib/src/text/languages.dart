import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import 'texts.dart';
import 'texts_de.dart';
import 'texts_en.dart';
import 'texts_hr.dart';
import 'texts_sr.dart';

/// THE LANGUAGES THAT EXIST, in the order of the settings page. The only place in Dart where a new one is added; Android
/// and iPhone have lists of their own (locales_config.xml, Info.plist).
///
/// Not final only so that tests can add a language of their own.
Map<Language, Texts> languages = const {
  Language.en: TextsEn(),
  Language.de: TextsDe(),
  Language.hr: TextsHr(),
  Language.sr: TextsSr(),
};

/// The texts to use for a choice in the settings, on a phone with the language [phone].
Texts textsFor(Language chosen, Locale phone) => languages[languageFor(chosen, phone)] ?? const TextsEn();

/// The language that fits best, whether its texts exist or not. Never [Language.system].
Language languageFor(Language chosen, Locale phone) => chosen != Language.system
    ? chosen
    : switch (phone.languageCode) {
        'de' => Language.de,
        // Bosnian, Montenegrin and the old common code: close enough to read Croatian with ease.
        'hr' || 'bs' || 'sh' || 'cnr' => Language.hr,
        'sr' || 'mk' => Language.sr,
        _ => Language.en,
      };

/// For MaterialApp: its own words, such as "Back", and the dates. English comes from the first of the delegates, which
/// has other words in a few places than the big collection.
Iterable<Locale> get supportedLocales => languages.values.map((t) => Locale(t.languageCode));
const wordsOfFlutter = [DefaultMaterialLocalizations.delegate, ...GlobalMaterialLocalizations.delegates];
