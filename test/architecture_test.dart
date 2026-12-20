import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Le réseau et le moteur restent du Dart pur : testables sans Flutter et
/// réutilisables par l'outil de simulation.
void main() {
  List<File> dartFiles(String dir) => [
    for (final e in Directory(dir).listSync(recursive: true))
      if (e is File && e.path.endsWith('.dart')) e,
  ];

  for (final (dir, forbidden) in [
    ('lib/network', ['package:flutter/', 'dart:ui']),
    ('packages/poker_engine/lib', ['package:flutter/', 'dart:ui', 'dart:io']),
  ]) {
    test('$dir reste du Dart pur', () {
      final files = dartFiles(dir);
      expect(files, isNotEmpty);
      for (final file in files) {
        final imports = file.readAsLinesSync().where(
          (l) => l.startsWith('import ') || l.startsWith('export '),
        );
        for (final line in imports) {
          for (final f in forbidden) {
            expect(line, isNot(contains(f)), reason: file.path);
          }
        }
      }
    });
  }
}
