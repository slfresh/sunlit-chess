import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../text/texts.dart';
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
      title: texts.about,
      children: [
        Text('${texts.aboutLicence}\n\n$_copyright', style: text),
        if (site != null) _WebButton(texts.sourceCode, site.resolve('/source'), services.phone),
        SectionTitle(texts.enginesTitle),
        Text(texts.aboutEngines, style: text),
        SectionTitle(texts.rulesTitle),
        Text(texts.aboutRules, style: text),
        if (services.puzzles != null) ...[SectionTitle(texts.puzzles), Text(texts.aboutPuzzles, style: text)],
        SectionTitle(texts.privacyTitle),
        Text(texts.aboutPrivacy, style: text),
        if (site != null) _WebButton(texts.privacyPolicy, site.resolve('/privacy'), services.phone),
        const SizedBox(height: 22),
        PanelButton(
          label: texts.allLicences,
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
