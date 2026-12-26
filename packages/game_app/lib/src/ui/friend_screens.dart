import 'dart:async';
import 'dart:math';

import 'package:chess_core/chess_core.dart' show GameEnd, GameResult;
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:online_client/online_client.dart';

import '../online.dart';
import '../services.dart';
import '../theme.dart';
import '../words.dart';
import 'game_page.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44});
  final String? name;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: name == null || !onlineAvatars.contains(name)
        ? Icon(Icons.account_circle_outlined, size: size)
        : SvgPicture.asset('assets/avatars/$name.svg', package: 'game_app', width: size, height: size),
  );
}

/// Runs something with the server and shows a sentence when it does not work.
mixin AsksServer<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? problem;

  /// What [problem] is about, when it came from the server or the connection.
  OnlineError? error;

  Future<bool> ask(Future<void> Function() work) async {
    if (busy) return false;
    setState(() {
      busy = true;
      problem = null;
      error = null;
    });
    String? wrong;
    OnlineError? kind;
    try {
      await work();
    } on OnlineException catch (e) {
      kind = e.error;
      wrong = e.error.message;
    } on Object catch (e) {
      debugPrint('ONLINE ${e.runtimeType}');
      wrong = 'Something went wrong on this phone. Please try again.';
    }
    if (!mounted) return false;
    setState(() {
      busy = false;
      problem = wrong;
      error = kind;
    });
    return wrong == null;
  }

  Widget get problemText => problem == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            liveRegion: true,
            child: Text(problem!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        );
}

/// The saved player cannot be read. [load] may work the next time; giving up on the player is the last way out.
class _UnreadablePlayer extends StatefulWidget {
  const _UnreadablePlayer({required this.services});
  final AppServices services;
  @override
  State<_UnreadablePlayer> createState() => _UnreadablePlayerState();
}

class _UnreadablePlayerState extends State<_UnreadablePlayer> with AsksServer {
  OnlineAccount get account => widget.services.online!;

  @override
  Widget build(BuildContext context) => TextPage(
    title: 'Play a friend',
    bottom: PanelButton(label: 'Try again', strong: true, onPressed: account.load),
    children: [
      const Text(
        'This phone could not open your saved player. '
        'If this keeps happening, start with a new one. Games on this phone stay.',
        style: TextStyle(fontSize: 18),
      ),
      if (widget.services.website case final site?) ...[
        const SizedBox(height: 14),
        Text(
          'The old player on the server is deleted by itself after 12 months without friend games. '
          'With its deletion code you can delete it now on the web page ${site.host}/delete.',
          style: const TextStyle(fontSize: 18),
        ),
      ],
      const SizedBox(height: 20),
      PanelButton(label: 'Start with a new player', busy: busy, onPressed: () => ask(account.forgetMe)),
      problemText,
    ],
  );
}

/// What has to come first on every page about friends: the saved player, or a new one. Null when there is a player.
Widget? playerFirst(AppServices services, {bool invited = false}) {
  final account = services.online!;
  if (account.unreadable) return _UnreadablePlayer(services: services);
  if (!account.ready) {
    return const TextPage(
      title: 'Play a friend',
      children: [
        SizedBox(height: 24),
        Center(child: CircularProgressIndicator()),
      ],
    );
  }
  return account.me == null ? ProfileScreen(services: services, invited: invited) : null;
}

/// Everything about friend games: who you are, the open game, a new invite, or a friend's code.
class FriendScreen extends StatefulWidget {
  const FriendScreen({super.key, required this.services});
  final AppServices services;
  @override
  State<FriendScreen> createState() => _FriendScreenState();
}

class _FriendScreenState extends State<FriendScreen> with AsksServer {
  static const _times = [
    OnlineTime(initial: Duration(minutes: 3), increment: Duration(seconds: 2)),
    OnlineTime(initial: Duration(minutes: 5), increment: Duration(seconds: 3)),
    OnlineTime(initial: Duration(minutes: 10), increment: Duration(seconds: 5)),
    OnlineTime(initial: Duration(minutes: 15), increment: Duration(seconds: 10)),
    OnlineTime(initial: Duration(minutes: 30)),
  ];
  OnlineAccount get account => widget.services.online!;
  final _code = TextEditingController();
  OnlineTime _time = _times[2];
  Side? _side;

  @override
  void initState() {
    super.initState();
    unawaited(account.load());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _play({bool send = false}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FriendGameScreen(services: widget.services, send: send),
    ),
  );

  /// Typing a code is only for when the link does not work.
  bool _typing = false;

  Future<void> _start(Future<void> Function() work, {bool send = false}) async {
    if (await ask(work)) {
      _code.clear();
      _play(send: send);
    } else if (mounted && account.me == null) {
      problem = null; // "Choose your player" is shown now and says it.
    }
  }

  Future<void> _join() async {
    final code = readInviteCode(_code.text);
    if (code == null) return setState(() => problem = 'An invite code has 8 letters and numbers.');
    await _start(() => account.join(code));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      if (playerFirst(widget.services) case final page?) return page;
      return TextPage(
        title: 'Play a friend',
        children: [
          Row(
            spacing: 12,
            children: [
              Avatar(account.avatar, size: 52),
              Expanded(
                child: Text(account.name ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ProfileScreen(services: widget.services, editing: true)),
                ),
                child: const Text('Change'),
              ),
            ],
          ),
          problemText,
          if (account.open != null) ...[
            const SectionTitle('Your open game'),
            PanelButton(label: 'Continue', strong: true, onPressed: _play),
          ] else ...[
            const SectionTitle('Invite a friend'),
            Choices(
              values: _times,
              selected: _time,
              label: onlineTimeWords,
              onChanged: (t) => setState(() => _time = t),
            ),
            const SizedBox(height: 12),
            Choices<Side?>(
              values: const [Side.white, null, Side.black],
              selected: _side,
              label: (s) => s == null ? 'Random' : colourName(s),
              onChanged: (s) => setState(() => _side = s),
            ),
            const SizedBox(height: 14),
            PanelButton(
              label: 'Send an invite link',
              icon: Icons.ios_share,
              strong: true,
              busy: busy,
              onPressed: () => _start(() => account.invite(_time, _side), send: true),
            ),
            const SizedBox(height: 12),
            const Text(
              'Choose WhatsApp or any other app, then come back here. The game starts when you are both in the app.',
              style: TextStyle(fontSize: 16),
            ),
            const SectionTitle('Did a friend invite you?'),
            const Text('Tap the link in your friend\'s message.', style: TextStyle(fontSize: 16)),
            if (!_typing)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => _typing = true), child: const Text('I have a code')),
              )
            else ...[
              const SizedBox(height: 14),
              TextField(
                controller: _code,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(fontSize: 22, letterSpacing: 3),
                decoration: const InputDecoration(labelText: 'Invite code', border: OutlineInputBorder()),
                onSubmitted: (_) => _join(),
              ),
              const SizedBox(height: 12),
              PanelButton(label: 'Join', busy: busy, onPressed: _join),
            ],
          ],
        ],
      );
    },
  );
}

String onlineTimeWords(OnlineTime t) {
  final m = t.initial.inMinutes, s = t.increment.inSeconds;
  return s == 0 ? '$m min' : '$m min + $s sec';
}

/// Picks a name and a picture. There is no sign-up and nothing to type.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.services, this.editing = false, this.invited = false});
  final AppServices services;
  final bool editing;

  /// A friend's invite is waiting behind this page.
  final bool invited;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with AsksServer {
  final _random = Random();
  OnlineAccount get account => widget.services.online!;
  late String _avatar = account.avatar ?? onlineAvatars[_random.nextInt(onlineAvatars.length)];
  late String _name = account.name ?? onlineNames[_random.nextInt(onlineNames.length)];
  late List<String> _names = _pick();

  /// A few names at a time; forty would be a wall.
  List<String> _pick() => [
    _name,
    ...([...onlineNames]
          ..remove(_name)
          ..shuffle(_random))
        .take(5),
  ];

  Future<void> _save() async {
    final saved = await ask(() => account.saveProfile(_name, _avatar));
    // Without a player the page behind has become "Choose your player".
    if (mounted && widget.editing && (saved || account.me == null)) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete your online data?'),
        content: Text(
          'Your online player is erased from the server, and your name and picture are taken out of your friend games '
          'there. Your friend can still see the moves for up to 30 days and keeps finished games on their own phone. '
          'Games on this phone stay. '
          '${account.open == null ? '' : 'A friend game that is still running is lost. Open your last game first if you want to keep it. '}'
          'This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (!(yes ?? false)) return;
    if (await ask(account.deleteEverything) && mounted) Navigator.pop(context);
  }

  /// Shown when the phone has no browser.
  Uri? _address;

  /// What the server keeps, before there is anything to keep.
  Widget _note(Uri? site) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Your player and your friend games are kept on our server in Germany. Your friend also sees whether you are '
        'connected. A player that is not used for 12 months is deleted.',
        style: TextStyle(fontSize: 15),
      ),
      if (_address case final a?)
        Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: SelectableText('$a'))
      else if (site != null)
        TextButton(
          onPressed: () async {
            final page = site.resolve('/privacy');
            if (!await widget.services.phone.open(page) && mounted) setState(() => _address = page);
          },
          child: const Text('Privacy policy'),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), save = widget.editing ? 'Save' : 'Continue';
    final button = PanelButton(label: save, strong: true, busy: busy, onPressed: _save);
    final note = widget.editing ? null : _note(widget.services.website);
    // On a small screen or with large text it would leave no room for the names and pictures.
    final fixed = MediaQuery.sizeOf(context).height > 240 + 360 * MediaQuery.textScalerOf(context).scale(16) / 16;
    return TextPage(
      title: widget.editing ? 'Your player' : 'Choose your player',
      bottom: note == null || !fixed
          ? button
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [note, button]),
      children: [
        if (account.gone)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Your online player no longer exists. Continue to make a new one.',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        Text(
          widget.invited
              ? 'A friend invites you to a game. First choose how your friend sees you. No sign-up needed.'
              : 'This is how your friend sees you. No sign-up needed.',
          style: const TextStyle(fontSize: 16),
        ),
        problemText,
        const SectionTitle('Name'),
        Choices(values: _names, selected: _name, label: (n) => n, onChanged: (n) => setState(() => _name = n)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _names = _pick()),
            icon: const Icon(Icons.refresh),
            label: const Text('Other names'),
          ),
        ),
        const SectionTitle('Picture'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in onlineAvatars)
              Semantics(
                button: true,
                selected: a == _avatar,
                label: a,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _avatar = a),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(width: 3, color: a == _avatar ? look.accent : const Color(0x00000000)),
                    ),
                    child: Avatar(a, size: 56),
                  ),
                ),
              ),
          ],
        ),
        if (note != null && !fixed) Padding(padding: const EdgeInsets.only(top: 22), child: note),
        if (widget.editing) ...[
          const SectionTitle('Your data'),
          const Text(
            'With this code you can delete your online data from the web, even without this phone. '
            'Keep it somewhere safe and do not share it.',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 8),
          SelectableText(
            account.me?.deletionCode ?? '',
            style: const TextStyle(fontSize: 19, letterSpacing: 1.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          PanelButton(label: 'Delete my online data', icon: Icons.delete_outline, onPressed: busy ? null : _delete),
        ],
      ],
    );
  }
}

/// The open friend game, from waiting for the friend to the rematch.
class FriendGameScreen extends StatefulWidget {
  const FriendGameScreen({super.key, required this.services, this.send = false});
  final AppServices services;

  /// A new invite: opens the phone's list of apps to send it with, without another tap.
  final bool send;
  @override
  State<FriendGameScreen> createState() => _FriendGameScreenState();
}

class _FriendGameScreenState extends State<FriendGameScreen> with WidgetsBindingObserver, AsksServer {
  OnlineAccount get account => widget.services.online!;
  late FriendGame _entry;
  late FriendGameController c;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connect(account.open!);
  }

  Timer? _patience;

  /// Connecting takes longer than usual.
  bool _slow = false;

  /// The app is not on screen, so nothing may start: a game begins as soon as both players are connected.
  bool _asleep = false;

  /// The error whose button was pressed. It stays on the page until that is done.
  OnlineError? _answered;

  /// Gone from the server on purpose; the page is about to close.
  bool _leaving = false;

  /// Asked for a rematch or accepted one. The server may not have answered yet.
  bool _wantsRematch = false;

  void _connect(FriendGame entry) {
    final kept = account.keptSince(entry.gameId);
    _entry = kept == null ? entry : FriendGame(gameId: entry.gameId, started: kept, link: entry.link);
    _slow = false;
    _patience?.cancel();
    _patience = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _slow = true);
    });
    c = FriendGameController(
      game: account.api.openGame(account.me!, entry.gameId),
      settings: widget.services.settings,
      feedback: widget.services.feedback,
      onFinished: (g) => widget.services.keepFriendGame(g, entry.started).ignore(),
    )..addListener(_follow);
    account.shown = (page: this, gameId: entry.gameId, status: c.snapshot?.status);
    // A messenger cannot come up while this page is being built.
    if (_send) WidgetsBinding.instance.addPostFrameCallback((_) => _sendNew());
  }

  /// For invite links that are tapped while this page is open.
  void _tell() {
    if (account.shown?.page != this) return;
    account.shown = (page: this, gameId: _entry.gameId, status: c.snapshot?.status);
  }

  void _sendNew() {
    if (!mounted || !_send || c.snapshot?.status != OnlineStatus.open) return;
    _send = false;
    _share();
  }

  late bool _send = widget.send;

  /// The invite in a message. The link alone is enough; a server without one still has the code.
  String get _invite => _entry.link == null
      ? 'Play chess with me. Type this code in $appName: ${_entry.gameId}'
      : 'Play chess with me in $appName. Tap the link to start:\n${_entry.link}';

  void _share() => unawaited(widget.services.phone.share(_invite));

  /// Another connection, to the same game or to the next one.
  void _again(FriendGame entry) {
    final old = c..removeListener(_follow);
    setState(() {
      _answered = null;
      if (entry.gameId != _entry.gameId) {
        _wantsRematch = false;
        problem = null; // It was about the game before.
      }
      _connect(entry);
    });
    old.dispose();
  }

  /// Goes to the game that is open now.
  void _next() {
    final here = ModalRoute.of(context), entry = account.open;
    // A page that is already sliding away must not start a game. "Continue" shows it.
    if (entry == null || here == null || !here.isActive) return;
    // A review or a dialog on top would hide that the clock is running.
    Navigator.of(context).popUntil((r) => r == here);
    _again(entry);
  }

  Future<void> _rematch() => c.run(() async {
    _wantsRematch = true;
    try {
      await c.game.offerRematch();
    } on OnlineException catch (e) {
      // Without a connection nobody knows whether it arrived.
      if (e.error != OnlineError.closed) _wantsRematch = false;
      rethrow;
    }
  });

  /// Both want another game: go there.
  void _follow() {
    final g = c.snapshot;
    widget.services.keepAwake(this, g?.status == OnlineStatus.starting || g?.status == OnlineStatus.playing);
    _tell();
    _sendNew();
    if (c.state.connection == OnlineConnection.online &&
        (problem == OnlineError.offline.message || problem == OnlineError.unavailable.message)) {
      setState(() => problem = null);
    }
    final next = c.snapshot?.rematchGameId;
    if (next == null || next == _entry.gameId) return;
    c.removeListener(_follow);
    unawaited(() async {
      await account.enter(next);
      if (!mounted) return;
      // Later, when somebody is looking.
      if (WidgetsBinding.instance.lifecycleState case final s? when _hidden(s)) {
        _asleep = true;
        return;
      }
      _next();
    }());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_asleep) return c.game.wake();
      _asleep = false;
      _next();
    } else if (_hidden(state) && !_asleep) {
      final s = c.snapshot?.status;
      if (s == OnlineStatus.playing || s == OnlineStatus.finished) return;
      _asleep = true;
      unawaited(c.game.close());
    }
  }

  static bool _hidden(AppLifecycleState s) => s == AppLifecycleState.hidden || s == AppLifecycleState.paused;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.services.keepAwake(this, false);
    if (account.shown?.page == this) account.shown = null;
    _patience?.cancel();
    final g = c.snapshot, over = g?.status == OnlineStatus.finished, id = _entry.gameId, game = c.game;
    final asked = over && g!.rematchGameId == null && (g.rematchOffer == g.you || _wantsRematch);
    c
      ..closesGame = !asked
      ..dispose();
    // Not right now: the page behind listens to it.
    if (over) unawaited(Future.microtask(() => account.leave(id)));
    // Left with the arrow or the phone's own back key instead of the button: "Continue" would only lead here again.
    if (_answered == null) {
      switch (c.state.problem) {
        case OnlineError.unauthorized:
          Future.microtask(account.playerGone).ignore();
        case OnlineError.notFound:
          Future.microtask(() => account.leave(id)).ignore();
        case _:
      }
    }
    if (asked) unawaited(account.withdrawRematch(game));
    super.dispose();
  }

  Future<void> _confirm(String title, String yes, Future<void> Function() then) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    );
    if (sure ?? false) await then();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final g = c.snapshot;
      if (_answered case final p?) return _lost(p);
      if (c.state.problem case final p? when !_asleep && !busy && !_leaving && (g == null || p != OnlineError.closed)) {
        return _lost(p);
      }
      if (g == null) {
        return _message('Connecting', [
          const Center(child: CircularProgressIndicator()),
          if (_slow)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Semantics(
                liveRegion: true,
                child: const Text(
                  'There is no answer yet. Please check your connection.',
                  style: TextStyle(fontSize: 18),
                ),
              ),
            ),
        ]);
      }
      return switch (g.status) {
        OnlineStatus.open => _waiting(g),
        OnlineStatus.starting => _starting(g),
        OnlineStatus.playing || OnlineStatus.finished => _board(g),
      };
    },
  );

  Widget _message(String title, List<Widget> children, {Widget? bottom}) =>
      TextPage(title: title, bottom: bottom, children: [const SizedBox(height: 24), ...children]);

  Widget _lost(OnlineError e) => _message(
    'Play a friend',
    [Text(e.message, style: const TextStyle(fontSize: 18)), problemText],
    bottom: PanelButton(
      label: e == OnlineError.replaced ? 'Play here instead' : 'Back',
      strong: true,
      onPressed: () async {
        if (e == OnlineError.replaced) return _again(_entry);
        _answered = e;
        await _go(e == OnlineError.unauthorized ? account.playerGone : () => account.leave(_entry.gameId));
      },
    ),
  );

  Widget _waiting(GameSnapshot g) => _message('Waiting for your friend', [
    const Text(
      'Send the link to one friend and come back here. The game starts as soon as your friend has tapped it and you are '
      'both in the app. The link works for 24 hours.',
      style: TextStyle(fontSize: 18),
    ),
    const SizedBox(height: 24),
    PanelButton(label: 'Send the link', icon: Icons.ios_share, strong: true, onPressed: _share),
    const SizedBox(height: 10),
    PanelButton(
      label: 'Copy the link',
      icon: Icons.copy,
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: _invite));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
      },
    ),
    const SizedBox(height: 24),
    Semantics(
      label: 'If the link does not open the app, your friend can type the code ${g.gameId.split('').join(' ')}',
      excludeSemantics: true,
      child: Text(
        'If the link does not open the app, your friend can type this code: '
        '${g.gameId.substring(0, 4)}\u00a0${g.gameId.substring(4)}',
        style: const TextStyle(fontSize: 16),
      ),
    ),
    _connectionText,
    problemText,
  ], bottom: PanelButton(label: 'Cancel the invite', busy: busy, onPressed: _cancel));

  Future<void> _cancel() => _go(account.cancelInvite);

  /// Closes this page once [work] is done.
  Future<void> _go(Future<void> Function() work) async {
    final done = await ask(() async {
      await work();
      _leaving = true;
    });
    if (done && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
  }

  /// The page looks the same without a connection, but nothing can happen on it.
  Widget get _connectionText => c.state.connection == OnlineConnection.online || _asleep || busy || _leaving
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            liveRegion: true,
            child: const Text('No connection right now. Trying again.', style: TextStyle(fontSize: 16)),
          ),
        );

  Widget _starting(GameSnapshot g) => _message('Almost ready', [
    Row(
      spacing: 14,
      children: [
        Avatar(g.opponent?.avatar, size: 60),
        Expanded(
          child: Text(
            '${g.opponent?.name ?? 'Your friend'} is not in the app right now. The game starts as soon as you are both here.',
            style: const TextStyle(fontSize: 18),
          ),
        ),
      ],
    ),
    const SizedBox(height: 18),
    const Text(
      'The app sends no messages. Write to your friend: "I am ready, open Sunlit Chess." '
      'You can leave this page and come back.',
      style: TextStyle(fontSize: 18),
    ),
    _connectionText,
    problemText,
  ], bottom: PanelButton(label: 'Leave this game', busy: busy, onPressed: _cancel));

  Widget _board(GameSnapshot g) {
    final over = g.status == OnlineStatus.finished, friend = g.opponent?.name ?? 'Your friend';
    return GamePage(
      services: widget.services,
      title: onlineTimeWords(g.time),
      view: c.view,
      you: g.you,
      opponent: Seat(
        name: friend,
        about: over || g.opponentAwaySince == null ? colourName(g.you.opposite) : 'Not connected right now',
        picture: Avatar(g.opponent?.avatar),
      ),
      player: Seat(
        name: 'You',
        about: _status(g, friend),
        spoken: _spoken(g, friend),
        picture: Avatar(g.player(g.you)?.avatar),
      ),
      start: g.positions.first,
      moves: c.moves,
      ply: c.ply,
      onPly: c.goTo,
      timeLeft: c.timeLeft,
      clockTick: c.clockTick,
      running: over ? null : g.running,
      onSquareTapped: c.tap,
      onMoveDragged: c.drag,
      onLanded: c.landed,
      promoting: c.promoting != null,
      onPromote: c.promote,
      menu: [
        if (!over)
          PopupMenuItem(
            value: () => c.run(c.game.offerDraw),
            enabled: g.drawOffer == null,
            child: const Text('Offer a draw'),
          ),
        if (!over && g.canClaimDraw)
          PopupMenuItem(value: () => c.run(c.game.claimDraw), child: const Text('Claim a draw')),
        PopupMenuItem(
          value: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(services: widget.services))),
          child: const Text('Settings'),
        ),
      ],
      actions: _actions(g),
    );
  }

  List<Widget> _actions(GameSnapshot g) {
    Widget button(String label, VoidCallback? onPressed, {bool strong = false, IconData? icon, String? spoken}) =>
        Expanded(
          child: PanelButton(label: label, spoken: spoken, icon: icon, strong: strong, onPressed: onPressed),
        );
    if (g.status == OnlineStatus.finished) {
      final saved = g.moves.isEmpty ? null : savedFriendGame(g, _entry.started);
      return [
        if (saved != null)
          button(
            'Review',
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReviewScreen(services: widget.services, saved: saved),
              ),
            ),
          ),
        if (g.rematchOffer == g.you)
          button('Asked', null)
        else if (g.rematchOffer == null)
          button('Rematch', _rematch, strong: true)
        else
          button('Accept', _rematch, strong: true, spoken: 'Accept the rematch'),
      ];
    }
    if (g.drawOffer == g.you.opposite) {
      return [
        button('Decline', () => c.run(c.game.declineDraw), spoken: 'Decline the draw'),
        button('Accept', () => c.run(c.game.acceptDraw), strong: true, spoken: 'Accept the draw'),
      ];
    }
    return [
      if (c.secondsUntilClaim == 0)
        button('Claim win', () => c.run(c.game.claimAbandoned), strong: true, spoken: 'Claim the win'),
      button(
        'Resign',
        () => _confirm('Resign this game?', 'Resign', () => c.run(c.game.resign)),
        icon: Icons.flag_outlined,
      ),
    ];
  }

  /// The seconds are for the eyes; read aloud they would drown everything else for a minute.
  String? _spoken(GameSnapshot g, String friend) =>
      g.status == OnlineStatus.playing && c.notice == null && !c.lookingBack && (c.secondsUntilClaim ?? 0) > 0
      ? '$friend is away. You can claim the win after one minute.'
      : null;

  String _status(GameSnapshot g, String friend) {
    if (g.result case final r?) {
      final (title, why) = resultWords(
        GameResult(winner: r.winner, end: GameEnd.values.byName(r.end.name)),
        g.you,
        friend,
      );
      if (g.rematchOffer == g.you.opposite) return '$title. $friend wants a rematch';
      return '$title. ${c.notice ?? why}';
    }
    if (c.notice case final n?) return n;
    if (c.state.connection != OnlineConnection.online) return 'Reconnecting';
    if (c.lookingBack) return 'Looking back. Tap the board to return';
    if (g.drawOffer == g.you.opposite) return '$friend offers a draw';
    if (g.drawOffer == g.you) return 'Draw offered';
    if (c.secondsUntilClaim case final s? when s > 0) return '$friend is away. You can claim the win in $s s';
    if (c.secondsUntilClaim == 0) return '$friend is still away. You can claim the win now';
    if (!c.yourTurn) return '${colourName(g.you)}, waiting for $friend';
    return '${colourName(g.you)}${g.position.isCheck ? ', you are in check' : ', your move'}';
  }
}
