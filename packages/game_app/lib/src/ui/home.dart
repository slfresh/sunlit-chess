import 'dart:math';

import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../opponents.dart';
import '../services.dart';
import '../theme.dart';
import '../words.dart';
import 'friend_screens.dart';
import 'game_screen.dart';
import 'learn_screen.dart';
import 'past_games.dart';
import 'puzzle_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services});
  final AppServices services;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    widget.services.library.count().ignore();
    widget.services.library.current().ignore();
    widget.services.puzzleProgress.load().ignore();
    // Once this page is on screen; opening the board takes about a second.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.services.board3D?.warmUp());
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.services.library.ongoing,
      widget.services.library.anyFinished,
      widget.services.settings,
    ]),
    builder: (context, _) => _page(context, widget.services.library.ongoing.value),
  );

  Widget _page(BuildContext context, SavedGame? current) {
    final look = LookTheme.of(context);
    return Scaffold(
      body: SceneBackground(
        child: SafeArea(
          child: LayoutBuilder(
            // The title above and the buttons below; where they do not fit, the page scrolls.
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: 20,
                    children: [
                      Narrow(
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  appName,
                                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, shadows: look.textShadow),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Settings',
                              icon: const Icon(Icons.settings_outlined),
                              onPressed: () => _open(SettingsScreen(services: widget.services)),
                            ),
                          ],
                        ),
                      ),
                      Narrow(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: [
                            if (!widget.services.settings.value.seenIntro) _newHere(look),
                            if (current != null)
                              PanelButton(
                                label: 'Continue against ${current.setup.level.playerName}',
                                strong: true,
                                onPressed: () => _open(
                                  GameScreen(services: widget.services, saved: current, onNewGame: _newInPlace),
                                ),
                              ),
                            ..._pairs([
                              PanelButton(
                                label: 'Play the computer',
                                strong: current == null,
                                onPressed: () => _open(NewGameScreen(services: widget.services, unfinished: current)),
                              ),
                              if (widget.services.online != null)
                                PanelButton(
                                  label: 'Play a friend',
                                  onPressed: () => _open(FriendScreen(services: widget.services)),
                                ),
                              if (widget.services.puzzles != null)
                                PanelButton(
                                  label: 'Puzzles',
                                  onPressed: () => _open(PuzzleScreen(services: widget.services)),
                                ),
                              // With nothing to see there it would only hide the board.
                              if (widget.services.library.anyFinished.value)
                                PanelButton(
                                  label: 'Past games',
                                  onPressed: () => _open(PastGamesScreen(services: widget.services)),
                                ),
                            ], firstWide: current == null),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Two buttons in a row, so that the scene stays in view. An odd one out gets the whole width.
  static List<Widget> _pairs(List<Widget> all, {required bool firstWide}) {
    final rest = [...all], wide = firstWide || rest.length.isOdd;
    return [
      if (wide) rest.removeAt(0),
      for (var i = 0; i < rest.length; i += 2)
        Row(spacing: 10, children: [for (final b in rest.skip(i).take(2)) Expanded(child: b)]),
    ];
  }

  /// One quiet line on the first start. No tour, nothing to click away before playing.
  Widget _newHere(Look look) => PanelButton(
    label: 'New to chess? See how to play',
    icon: Icons.school_outlined,
    onPressed: () {
      widget.services.settings.change((s) => s.copyWith(seenIntro: true));
      _open(LearnScreen(services: widget.services));
    },
  );

  void _newInPlace(BuildContext context) =>
      Navigator.of(context)
          .pushReplacement(MaterialPageRoute<void>(builder: (_) => NewGameScreen(services: widget.services)));
}

class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key, required this.services, this.unfinished});
  final AppServices services;

  /// The game that a new one would replace.
  final SavedGame? unfinished;
  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

enum _Colour { white, either, black }

class _NewGameScreenState extends State<NewGameScreen> {
  static const _times = <TimeControl?>[
    null,
    TimeControl(initial: Duration(minutes: 3), increment: Duration(seconds: 2)),
    TimeControl(initial: Duration(minutes: 5), increment: Duration(seconds: 3)),
    TimeControl(initial: Duration(minutes: 10), increment: Duration(seconds: 5)),
    TimeControl(initial: Duration(minutes: 15), increment: Duration(seconds: 10)),
    TimeControl(initial: Duration(minutes: 30)),
  ];
  OpponentLevel _level = OpponentLevel.casual;
  _Colour _colour = _Colour.white;
  TimeControl? _time;

  Future<void> _start() async {
    if (widget.unfinished case final old?) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Start a new game?'),
          content: Text('Your unfinished game against ${old.setup.level.playerName} will be deleted.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Start new')),
          ],
        ),
      );
      if (!(yes ?? false) || !mounted) return;
    }
    final human = switch (_colour) {
      _Colour.white => Side.white,
      _Colour.black => Side.black,
      _Colour.either => Random().nextBool() ? Side.white : Side.black,
    };
    final saved = SavedGame(
      GameSetup.start(level: _level, human: human, time: _time, now: DateTime.now()),
      ChessGame.start(time: _time),
    );
    widget.services.settings.change((s) => s.copyWith(seenIntro: true));
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          services: widget.services,
          saved: saved,
          onNewGame: (context) =>
              Navigator.of(context)
                  .pushReplacement(MaterialPageRoute<void>(builder: (_) => NewGameScreen(services: widget.services))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TextPage(
    title: 'New game',
    bottom: PanelButton(label: 'Play ${_level.playerName}', strong: true, onPressed: _start),
    children: [
      const SectionTitle('Opponent'),
      Choices(
        values: OpponentLevel.values,
        selected: _level,
        label: (l) => l.title,
        onChanged: (l) => setState(() => _level = l),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text('${_level.playerName}. ${_level.about}', style: const TextStyle(fontSize: 16)),
      ),
      const SectionTitle('You play'),
      Choices(
        values: _Colour.values,
        selected: _colour,
        label: (v) => const ['White', 'Random', 'Black'][v.index],
        onChanged: (v) => setState(() => _colour = v),
      ),
      const SectionTitle('Clock'),
      Choices(values: _times, selected: _time, label: timeWords, onChanged: (v) => setState(() => _time = v)),
    ],
  );
}
