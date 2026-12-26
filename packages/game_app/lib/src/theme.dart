import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'licences.dart';
import 'text/texts.dart';

/// The three looks. Colours and fonts come from the approved pictures in docs/art-directions.
enum Look {
  window(
    font: 'Alegreya Sans',
    ink: Color(0xFFFFF3DC),
    accent: Color(0xFFFFC65C),
    onAccent: Color(0xFF3A2312),
    panel: Color(0xE02C1A0E),
    ground: Color(0xFF3B2715),
    radius: 20,
    dark: true,
  ),
  porcelain(
    font: 'Petrona',
    ink: Color(0xFF142C74),
    accent: Color(0xFF142C74),
    onAccent: Color(0xFFF6F0E2),
    panel: Color(0xEEFAF5EA),
    ground: Color(0xFFDDE4D6),
    radius: 6,
    dark: false,
  ),
  quarry(
    font: 'Saira Condensed',
    ink: Color(0xFF20282A),
    accent: Color(0xFFA24A1F),
    onAccent: Color(0xFFFFF6EC),
    panel: Color(0xF0EEEEE8),
    ground: Color(0xFFC9CCC8),
    radius: 0,
    dark: false,
  );

  const Look({
    required this._font,
    required this.ink,
    required this.accent,
    required this.onAccent,
    required this.panel,
    required this.ground,
    required this.radius,
    required this.dark,
  });
  final String _font;
  final Color ink, accent, onAccent, panel, ground;
  final double radius;
  final bool dark;

  /// Of the three fonts only Alegreya Sans has Cyrillic letters.
  String get font => texts.languageCode == 'sr' ? window._font : _font;

  Color get dim => ink.withValues(alpha: .86);
  Color get line => ink.withValues(alpha: .18);

  /// Keeps words readable where they lie on sunlit wood.
  List<Shadow> get textShadow =>
      dark ? const [Shadow(color: Color(0xCC1E0E04), blurRadius: 6, offset: Offset(0, 1))] : const [];

  ThemeData get material {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(primary: accent, onPrimary: onAccent, surface: panel.withValues(alpha: 1), onSurface: ink);
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: font,
      package: 'game_app',
      scaffoldBackgroundColor: ground,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      iconTheme: IconThemeData(color: ink),
      appBarTheme: AppBarThemeData(iconTheme: IconThemeData(color: ink)),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: ink)),
      textTheme: _fullHeightDigits(base.textTheme.apply(bodyColor: ink, displayColor: ink)),
      extensions: [LookTheme(this)],
    );
  }
}

class LookTheme extends ThemeExtension<LookTheme> {
  const LookTheme(this.look);
  final Look look;
  static Look of(BuildContext context) => Theme.of(context).extension<LookTheme>()!.look;
  @override
  LookTheme copyWith() => this;
  @override
  LookTheme lerp(LookTheme? other, double t) => t < .5 ? this : other ?? this;
}

/// Alegreya Sans has digits of different heights, in which a clock at 10:45 looks like "1o:45".
const fullHeightDigits = FontFeature.liningFigures();

TextTheme _fullHeightDigits(TextTheme t) {
  TextStyle? lining(TextStyle? s) => s?.copyWith(fontFeatures: const [fullHeightDigits]);
  return TextTheme(
    displayLarge: lining(t.displayLarge),
    displayMedium: lining(t.displayMedium),
    displaySmall: lining(t.displaySmall),
    headlineLarge: lining(t.headlineLarge),
    headlineMedium: lining(t.headlineMedium),
    headlineSmall: lining(t.headlineSmall),
    titleLarge: lining(t.titleLarge),
    titleMedium: lining(t.titleMedium),
    titleSmall: lining(t.titleSmall),
    bodyLarge: lining(t.bodyLarge),
    bodyMedium: lining(t.bodyMedium),
    bodySmall: lining(t.bodySmall),
    labelLarge: lining(t.labelLarge),
    labelMedium: lining(t.labelMedium),
    labelSmall: lining(t.labelSmall),
  );
}

/// The fonts' licence asks to be shown wherever the fonts go. The other parts come with them.
/// Nothing is read before somebody opens the list.
void addFontLicences() {
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in const [
      ('Alegreya Sans', 'alegreyasans'),
      ('Petrona', 'petrona'),
      ('Saira Condensed', 'sairacondensed'),
    ]) {
      final text = await rootBundle.loadString('packages/game_app/assets/fonts/OFL-$file.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
  LicenseRegistry.addLicense(partLicences);
}
