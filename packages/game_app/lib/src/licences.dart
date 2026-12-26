import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Licences of this app and of the parts in C, C++, Java and Kotlin, which are missing in Flutter's own list.
/// The file is laid out like Flutter's: names, an empty line, the text, and 80 hyphens before the next names.
Stream<LicenseEntry> partLicences() async* {
  final file = await rootBundle.loadString('packages/game_app/assets/licences/notices.txt', cache: false);
  for (final part in file.replaceAll('\r\n', '\n').split('\n${'-' * 80}\n')) {
    final names = part.indexOf('\n\n');
    yield LicenseEntryWithLineBreaks(part.substring(0, names).split('\n'), part.substring(names + 2));
  }
}
