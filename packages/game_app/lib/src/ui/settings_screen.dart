import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../settings.dart';
import '../text/languages.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'about_screen.dart';
import 'learn_screen.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: services.settings,
    builder: (context, _) {
      final c = services.settings, s = c.value;
      Widget toggle(String title, bool value, Settings Function(Settings s, bool on) edit, [String? about]) =>
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(title, style: const TextStyle(fontSize: 17)),
            subtitle: about == null ? null : Text(about),
            value: value,
            onChanged: (on) => c.change((s) => edit(s, on)),
          );
      return TextPage(
        title: texts.settings,
        children: [
          if (languages.length > 1) ...[
            SectionTitle(texts.languageTitle),
            Choices(
              values: [Language.system, ...languages.keys],
              selected: s.language,
              label: (l) => languages[l]?.languageName ?? texts.automaticLanguage,
              onChanged: (l) => c.change((s) => s.copyWith(language: l)),
            ),
          ],
          SectionTitle(texts.lookTitle),
          Choices(
            values: Look.values,
            selected: s.look,
            label: texts.look,
            onChanged: (l) => c.change((s) => s.copyWith(look: l)),
          ),
          if (services.board3D?.available.value ?? false) ...[
            SectionTitle(texts.boardTitle),
            Choices(
              values: BoardMode.values,
              selected: s.board,
              label: (m) => m == BoardMode.threeD ? texts.board3D : texts.board2D,
              onChanged: (m) => c.change((s) => s.copyWith(board: m)),
            ),
            SectionTitle(texts.detailTitle),
            Choices(
              values: Detail.values,
              selected: s.detail,
              label: (d) => switch (d) {
                Detail.auto => texts.detailAuto,
                Detail.high => texts.detailHigh,
                Detail.medium => texts.detailMedium,
                Detail.low => texts.detailLow,
              },
              onChanged: (d) => c.change((s) => s.copyWith(detail: d)),
            ),
          ],
          SectionTitle(texts.playingTitle),
          toggle(texts.showTargets, s.showTargets, (s, on) => s.copyWith(showTargets: on)),
          toggle(texts.showCoordinates, s.coordinates, (s, on) => s.copyWith(coordinates: on)),
          toggle(texts.alwaysQueen, s.alwaysQueen, (s, on) => s.copyWith(alwaysQueen: on)),
          SectionTitle(texts.soundTitle),
          toggle(texts.sound, s.sound, (s, on) => s.copyWith(sound: on)),
          toggle(texts.vibration, s.vibration, (s, on) => s.copyWith(vibration: on)),
          const SizedBox(height: 22),
          for (final (label, page) in [
            (texts.howToPlay, LearnScreen(services: services)),
            (texts.about, AboutScreen(services: services)),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PanelButton(
                label: label,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
              ),
            ),
        ],
      );
    },
  );
}
