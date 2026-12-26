import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../services.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'review_screen.dart';
import 'widgets.dart';

class PastGamesScreen extends StatefulWidget {
  const PastGamesScreen({super.key, required this.services});
  final AppServices services;
  @override
  State<PastGamesScreen> createState() => _PastGamesScreenState();
}

class _PastGamesScreenState extends State<PastGamesScreen> {
  static const _page = 100;
  List<SavedGame>? _games;
  int _limit = _page;
  bool _older = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final g = await widget.services.library.finished(limit: _limit);
    final older = await widget.services.library.count() > _limit;
    if (!mounted) return;
    setState(() {
      _games = g;
      _older = older;
    });
  }

  Future<void> _delete(SavedGame g) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(texts.deleteGameQuestion),
        content: Text(texts.cannotBeBroughtBack),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(texts.keepIt)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(texts.delete)),
        ],
      ),
    );
    if (!(yes ?? false)) return;
    await widget.services.library.delete(g);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), games = _games;
    return TextPage(
      title: texts.pastGames,
      children: [
        if (games != null && games.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(texts.noPastGames, style: const TextStyle(fontSize: 17)),
          ),
        for (final g in games ?? const <SavedGame>[])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: look.panel,
              borderRadius: BorderRadius.circular(look.radius),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                title: Text(
                  texts.pastGameTitle(
                    won: switch (g.game.result!.winner) {
                      null => null,
                      final w => w == g.setup.human,
                    },
                    opponent: g.setup.opponentName,
                  ),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  texts.pastGameAbout(
                    date: MaterialLocalizations.of(context).formatMediumDate(g.setup.started),
                    you: g.setup.human,
                    moves: (g.game.moves.length + 1) ~/ 2,
                  ),
                  style: TextStyle(fontSize: 15, color: look.dim),
                ),
                trailing: IconButton(
                  tooltip: texts.deleteGame,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(g),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ReviewScreen(services: widget.services, saved: g),
                  ),
                ),
              ),
            ),
          ),
        if (_older)
          PanelButton(
            label: texts.showOlderGames,
            onPressed: () {
              _limit += _page;
              _load();
            },
          ),
      ],
    );
  }
}
