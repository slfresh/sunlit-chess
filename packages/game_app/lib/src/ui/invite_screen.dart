import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:online_client/online_client.dart';

import '../online.dart';
import '../services.dart';
import '../words.dart';
import 'friend_screens.dart';
import 'widgets.dart';

/// A friend's invite link was tapped: shows who invites, and one button to play.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.services, required this.code});
  final AppServices services;
  final String code;
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> with AsksServer {
  OnlineAccount get account => widget.services.online!;
  InvitePreview? _invite;

  /// For whom the server was asked. A new player has to ask again.
  OnlineIdentity? _asked;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    account.addListener(_look);
    unawaited(account.load());
    // Not while this page is being put up.
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    account.removeListener(_look);
    super.dispose();
  }

  void _look() {
    if (!mounted || _leaving) return;
    final me = account.me;
    if (me == null) _asked = null;
    if (!account.ready || me == null) return;
    // Also when an earlier try is answered only now.
    if (account.open?.gameId == widget.code) return _play();
    if (me == _asked) return;
    _asked = me;
    unawaited(_lookUp());
  }

  Future<void> _lookUp() => ask(_read);

  Future<void> _read() async {
    try {
      _invite = await account.lookUp(widget.code);
    } on OnlineException catch (e) {
      _invite = null;
      // Perhaps it was this player, and the answer got lost: then the server lets them in again.
      if (e.error != OnlineError.inviteUsed || account.keptSince(widget.code) != null || _hasOther) rethrow;
      await account.join(widget.code);
    }
  }

  void _play() {
    if (_leaving || !mounted || account.open == null) return;
    _leaving = true;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => FriendGameScreen(services: widget.services)))
        .ignore();
  }

  /// The other friend game of this phone. One at a time: a second one would run out of time unseen.
  bool get _hasOther => account.open != null && account.open!.gameId != widget.code;

  /// Friends often send each other links. So nothing is given up before this invite is known to be good, and never a game that
  /// a friend has joined.
  Future<void> _accept() => ask(() async {
    if (_hasOther) {
      await _read();
      if (_hasOther) await _giveUpOther();
    }
    await account.join(widget.code);
  });

  Future<void> _giveUpOther() async {
    final other = account.open!;
    try {
      await account.cancelInvite(onlyOpen: true);
    } on OnlineException catch (e) {
      if (e.error != OnlineError.gameOver) rethrow;
      // It ended while nobody was looking.
      if (await account.lastLook() case final g?) await widget.services.keepFriendGame(g, other.started);
      await account.leave(other.gameId);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      if (playerFirst(widget.services, invited: true) case final page?) return page;
      if (_hasOther && (error == OnlineError.alreadyStarted || (_invite == null && _lost))) {
        return _page([
          Text(
            error == OnlineError.alreadyStarted
                ? 'A friend is already in your other game. Play that one first.'
                : 'This invite is no longer there. But you have another friend game open.',
            style: const TextStyle(fontSize: 18),
          ),
        ], PanelButton(label: 'Go to my other game', strong: true, onPressed: _play));
      }
      if (_invite case final invite?) return _shown(invite);
      if (problem == null) return _page(const [Center(child: CircularProgressIndicator())]);
      return _page(
        [
          if (account.keptSince(widget.code) != null)
            const Text('You have already played this game.', style: TextStyle(fontSize: 18))
          else
            problemText,
        ],
        !_lost
            ? PanelButton(label: 'Try again', strong: true, busy: busy, onPressed: _lookUp)
            : PanelButton(label: 'Back', strong: true, onPressed: () => Navigator.pop(context)),
      );
    },
  );

  /// Trying again would not help.
  bool get _lost => switch (error) {
    OnlineError.offline || OnlineError.unavailable || OnlineError.rateLimited || null => false,
    _ => true,
  };

  Widget _page(List<Widget> children, [Widget? bottom]) =>
      TextPage(title: 'Your friend\'s invite', bottom: bottom, children: [const SizedBox(height: 24), ...children]);

  Widget _shown(InvitePreview invite) => _page([
    Center(child: Avatar(invite.from.avatar, size: 128)),
    const SizedBox(height: 20),
    Text(
      '${invite.from.name} wants to play chess with you',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 14),
    Text(
      'You play ${colourName(invite.side)}\n${onlineTimeWords(invite.time)} each',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 18),
    ),
    if (_hasOther && account.open?.link != null)
      const Padding(
        padding: EdgeInsets.only(top: 14),
        child: Text(
          'The invite you have sent yourself is then cancelled.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16),
        ),
      ),
    Center(child: problemText),
  ], PanelButton(label: 'Play', strong: true, busy: busy, onPressed: _accept));
}
