import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Where English may stand outside lib/src/text, and why.
const _allowed = {
  'packages/chess_core/lib/': 'tags of PGN files and messages of exceptions',
  'packages/chess_engine/lib/': 'commands for the engines and messages of exceptions',
  'packages/online_client/lib/src/online_api.dart': 'an address that only a developer can get wrong',
  'packages/game_app/lib/src/school/':
      'mistakes in the lesson files, found by a test; the lessons are in assets/school',
  'packages/game_app/lib/src/services.dart': 'the name of the app, the same in every language',
  'packages/game_app/lib/src/ui/about_screen.dart': 'the copyright line belongs to the licence',
  'packages/review_core/lib/src/words.dart': 'the English of ReviewWords; TextsEn has it from there',
  'packages/board_api/lib/words.dart': 'the English of BoardWords; TextsEn has it from there',
  'packages/online_client/lib/src/online_error.dart': 'for the logs; the app shows texts.onlineError',
  'packages/online_client/lib/src/presets.dart': 'player names, the same in every language',
  'packages/game_app/lib/src/opponents.dart': 'names of the computer players, the same in every language',
  'packages/game_app/lib/src/theme.dart': 'names of fonts',
  'packages/board_2d/lib/src/theme.dart': 'names for tests; the app shows texts.look',
  'apps/mobile/lib/dev/': 'checks for developers, not part of the app',
};

/// Two words in a row, or one word with a capital letter.
final _english = RegExp(r'[A-Za-z]{2,}[,.:;!?]? [A-Za-z]{1,}|^[A-Z][a-z]+[.!?]?$');

/// Nobody but developers reads these.
final _forDevelopers = RegExp(
  r'debugDescription|\b(debugPrint|print|assert)\(|Exception\(|Error\(|InvalidGameData\(|IllegalMove\(|toString\(\)',
);

void main() {
  test('every text a player can see stands in lib/src/text', () {
    final root = Directory('../..').absolute.uri;
    final folders = [
      for (final p in Directory('../../packages').listSync().whereType<Directory>()) Directory('${p.path}/lib'),
      Directory('../../apps/mobile/lib'),
    ];
    final loose = <String>[], used = <String>{};
    var files = 0;
    for (final file in folders.expand((f) => f.listSync(recursive: true)).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      files++;
      final path = file.absolute.uri.normalizePath().path.substring(root.normalizePath().path.length);
      if (path.startsWith('packages/game_app/lib/src/text/')) continue;
      final source = file.readAsStringSync().replaceAll('\r\n', '\n'), lines = source.split('\n');
      for (final (line, text) in _strings(source)) {
        if (!_english.hasMatch(text) || _forDevelopers.hasMatch(lines[line])) continue;
        final reason = _allowed.keys.where(path.startsWith).firstOrNull;
        reason == null ? loose.add('$path:${line + 1}: $text') : used.add(reason);
      }
    }
    expect(files, greaterThan(50));
    expect(loose, isEmpty, reason: 'These belong into Texts, see docs/TEXTS.md:\n${loose.join('\n')}');
    expect(used, _allowed.keys.toSet(), reason: 'an exception that is not needed any more');
  });

  test('the search finds strings inside strings and leaves out comments', () {
    const source =
        "f('a \${b ? 'Hello there' : \"No\"} c'); // it's 'not this'\n/* 'nor this' */ g(r'\\d', '''two\nlines''');";
    expect([for (final (_, text) in _strings(source)) text], ['Hello there', 'No', 'a … c', r'\d', 'two\nlines']);
  });
}

/// Every string in Dart code with the number of its line. What is inserted into a string becomes "…".
List<(int, String)> _strings(String s) {
  final found = <(int, String)>[];
  var i = 0;
  late final void Function(bool inserted) code;

  void string({required bool raw}) {
    final line = '\n'.allMatches(s.substring(0, i)).length, text = StringBuffer();
    final end = s.startsWith(s[i] * 3, i) ? s[i] * 3 : s[i];
    i += end.length;
    while (!s.startsWith(end, i)) {
      if (!raw && s.startsWith(r'${', i)) {
        i += 2;
        text.write('…');
        code(true);
      } else {
        if (!raw && s[i] == r'\') i++;
        text.write(s[i++]);
      }
    }
    i += end.length;
    found.add((line, '$text'));
  }

  code = (inserted) {
    var depth = 0;
    while (i < s.length) {
      if (s.startsWith('//', i)) {
        i = s.indexOf('\n', i);
        if (i < 0) i = s.length;
      } else if (s.startsWith('/*', i)) {
        i = s.indexOf('*/', i) + 2;
      } else if (s[i] == "'" || s[i] == '"') {
        string(raw: i > 0 && s[i - 1] == 'r');
      } else {
        if (s[i] == '{') depth++;
        if (s[i++] == '}' && depth-- == 0 && inserted) return;
      }
    }
  };
  code(false);
  return found;
}
