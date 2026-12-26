import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:online_client/online_client.dart';

import '../services.dart';
import 'home.dart';
import 'invite_screen.dart';

class ChessApp extends StatefulWidget {
  const ChessApp({super.key, required this.services});
  final AppServices services;
  @override
  State<ChessApp> createState() => _ChessAppState();
}

class _ChessAppState extends State<ChessApp> {
  AppServices get services => widget.services;
  final _pages = GlobalKey<NavigatorState>();
  final _notes = GlobalKey<ScaffoldMessengerState>();

  /// The latest link.
  Object? _asked;

  @override
  void initState() {
    super.initState();
    services.phone.onLink = _follow;
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    services.phone.onLink = null;
    super.dispose();
  }

  void _follow() => unawaited(_followLink());

  /// Somebody has tapped an invite link in another app.
  Future<void> _followLink() async {
    final Uri? link;
    try {
      link = await services.phone.takeLink();
    } on PlatformException catch (e) {
      return debugPrint('LINK ${e.code}');
    }
    final account = services.online, site = services.website, pages = _pages.currentState;
    if (link == null || account == null || site == null || pages == null) return;
    // Any app can start this one with any address.
    if (link.scheme != site.scheme || link.host != site.host || !link.path.startsWith('/i/')) return;
    final code = inviteCodeOf(link, site);
    if (code == null) return _say('This invite link is not complete. Ask your friend to send it again.');
    final asked = _asked = Object();
    bool running() => account.shown?.status == OnlineStatus.playing && account.shown?.gameId != code;
    // What the page knows is from before the app was left. The server tells it right after coming back.
    for (var i = 0; i < 20 && running(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted || asked != _asked) return; // Another link has been tapped since.
    if (running()) return _say('Finish this game first, then tap the link again.');
    if (account.shown?.gameId == code) return; // Its page is open already.
    // Its page would forget it only after sliding away.
    if (account.shown case final over? when over.status == OnlineStatus.finished) await account.leave(over.gameId);
    if (!pages.mounted) return;
    // A game against the computer is saved and waits; an open invite stays open.
    pages.popUntil((page) => page.isFirst);
    await pages.push(
      MaterialPageRoute<void>(
        builder: (_) => InviteScreen(services: services, code: code),
      ),
    );
  }

  void _say(String text) => _notes.currentState?.showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: services.settings,
    builder: (context, _) => MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: _pages,
      scaffoldMessengerKey: _notes,
      theme: services.settings.value.look.material,
      builder: (context, page) {
        final icons = services.settings.value.look.dark ? Brightness.light : Brightness.dark;
        return AnnotatedRegion(
          value: SystemUiOverlayStyle(
            statusBarColor: const Color(0x00000000),
            systemNavigationBarColor: const Color(0x00000000),
            statusBarIconBrightness: icons,
            systemNavigationBarIconBrightness: icons,
          ),
          child: page!,
        );
      },
      home: HomeScreen(services: services),
    ),
  );
}
