import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../settings.dart';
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
        title: 'Settings',
        children: [
          const SectionTitle('Look'),
          Choices(
            values: Look.values,
            selected: s.look,
            label: (l) => l.title,
            onChanged: (l) => c.change((s) => s.copyWith(look: l)),
          ),
          if (services.board3D?.available.value ?? false) ...[
            const SectionTitle('Board'),
            Choices(
              values: BoardMode.values,
              selected: s.board,
              label: (m) => m == BoardMode.threeD ? '3D board' : '2D board',
              onChanged: (m) => c.change((s) => s.copyWith(board: m)),
            ),
            const SectionTitle('3D detail'),
            Choices(
              values: Detail.values,
              selected: s.detail,
              label: (d) => const ['Automatic', 'High', 'Medium', 'Low'][d.index],
              onChanged: (d) => c.change((s) => s.copyWith(detail: d)),
            ),
          ],
          const SectionTitle('Playing'),
          toggle('Show where a piece can go', s.showTargets, (s, on) => s.copyWith(showTargets: on)),
          toggle('Letters and numbers on the 2D board', s.coordinates, (s, on) => s.copyWith(coordinates: on)),
          toggle('In games, always promote to a queen', s.alwaysQueen, (s, on) => s.copyWith(alwaysQueen: on)),
          const SectionTitle('Sound and touch'),
          toggle('Sound', s.sound, (s, on) => s.copyWith(sound: on)),
          toggle('Vibration', s.vibration, (s, on) => s.copyWith(vibration: on)),
          const SizedBox(height: 22),
          for (final (label, page) in [
            ('How to play', LearnScreen(services: services)),
            ('About', AboutScreen(services: services)),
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
