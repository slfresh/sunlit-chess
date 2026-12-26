import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import 'home.dart';

class ChessApp extends StatelessWidget {
  const ChessApp({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: services.settings,
    builder: (context, _) => MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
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
