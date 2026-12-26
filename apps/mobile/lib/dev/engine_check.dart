// Runs all the real chess engines once on a phone. Not part of the app. Prints ENGINE lines, then CHECK_DONE.
//   flutter build apk --profile -t lib/dev/engine_check.dart
// ignore_for_file: avoid_print
import 'package:chess_engine/chess_engine.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ColoredBox(color: Color(0xFF2A1B10)));
  final ok = await runEngineSelfCheck(log: print);
  print(ok ? 'CHECK_DONE' : 'CHECK_FAILED');
}
