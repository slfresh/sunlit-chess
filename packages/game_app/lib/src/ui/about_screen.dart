import 'package:material_ui/material_ui.dart';

import '../services.dart';
import 'widgets.dart';

const _copyright = 'Copyright 2026 the Sunlit Chess author';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(fontSize: 16);
    final site = services.website;
    return TextPage(
      title: 'About',
      children: [
        const Text(
          '$appName is free and open source under the GNU General Public License, version 3. '
          'You may use, study, share and change its code. It comes without any warranty. '
          'The name, the logo and the artwork are not part of that licence. '
          'You may pass the artwork on unchanged together with the app.\n\n'
          '$_copyright',
          style: text,
        ),
        if (site != null) _WebButton('Source code', site.resolve('/source'), services.phone),
        const SectionTitle('Chess engines'),
        const Text(
          'Stockfish and Fairy-Stockfish, by the Stockfish developers and Fabian Fichter (GPL 3).\n'
          'Leela Chess Zero, by the LCZero authors (GPL 3).\n'
          'Maia, a network that plays like people, by the Maia Chess project (GPL 3).',
          style: text,
        ),
        const SectionTitle('Rules and formulas'),
        const Text(
          'Chess rules by dartchess, from the Lichess project (GPL 3). '
          'The accuracy numbers in the review follow the method Lichess has published.',
          style: text,
        ),
        if (services.puzzles != null) ...[
          const SectionTitle('Puzzles'),
          const Text('Chosen from the free puzzle collection of lichess.org (CC0).', style: text),
        ],
        const SectionTitle('Privacy'),
        const Text(
          'Games against the computer, puzzles, reviews and settings stay on this phone. '
          'Games with friends go through our server in Germany, which keeps the name and picture you picked, '
          'a random player number and the moves. Finished friend games are deleted there after 30 days. '
          'If your phone makes backups, they contain your games, reviews and puzzle progress.',
          style: text,
        ),
        if (site != null) _WebButton('Privacy policy', site.resolve('/privacy'), services.phone),
        const SizedBox(height: 22),
        PanelButton(
          label: 'All licences',
          onPressed: () => showLicensePage(context: context, applicationName: appName, applicationLegalese: _copyright),
        ),
      ],
    );
  }
}

/// Opens a web page. Shows its address instead when the phone has no browser.
class _WebButton extends StatefulWidget {
  const _WebButton(this.label, this.page, this.phone);
  final String label;
  final Uri page;
  final Phone phone;

  @override
  State<_WebButton> createState() => _WebButtonState();
}

class _WebButtonState extends State<_WebButton> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: _failed
        ? SelectableText('${widget.page}', style: const TextStyle(fontSize: 16))
        : PanelButton(
            label: widget.label,
            onPressed: () async {
              if (!await widget.phone.open(widget.page) && mounted) setState(() => _failed = true);
            },
          ),
  );
}
