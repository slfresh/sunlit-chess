import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../services.dart';
import '../theme.dart';
import '../words.dart';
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
        title: const Text('Delete this game?'),
        content: const Text('It cannot be brought back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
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
      title: 'Past games',
      children: [
        if (games != null && games.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: Text('Finished games appear here, ready to review.', style: TextStyle(fontSize: 17)),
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
                title: Text(switch (g.game.result!.winner) {
                  null => 'Draw with ${g.setup.opponentName}',
                  final w when w == g.setup.human => 'You beat ${g.setup.opponentName}',
                  _ => 'You lost to ${g.setup.opponentName}',
                }, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${MaterialLocalizations.of(context).formatMediumDate(g.setup.started)}, '
                  '${colourName(g.setup.human)}, ${(g.game.moves.length + 1) ~/ 2} moves',
                  style: TextStyle(fontSize: 15, color: look.dim),
                ),
                trailing: IconButton(
                  tooltip: 'Delete this game',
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
            label: 'Show older games',
            onPressed: () {
              _limit += _page;
              _load();
            },
          ),
      ],
    );
  }
}
