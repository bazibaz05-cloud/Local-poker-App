import 'dart:io';

import 'package:test/test.dart';

/// Le moteur doit rester en Dart pur : ni Flutter, ni réseau, ni fichiers,
/// ni horloge système. Seules les bibliothèques ci-dessous sont autorisées.
const allowedDartLibraries = {'dart:math', 'dart:collection', 'dart:convert'};

void main() {
  test('aucune dépendance à Flutter, au réseau ou aux entrées/sorties', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    final importPattern = RegExp(
      r'''^\s*(import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final problems = <String>[];
    for (final file in files) {
      final source = file.readAsStringSync();
      for (final match in importPattern.allMatches(source)) {
        final uri = match.group(2)!;
        final isRelative = !uri.contains(':');
        final isOwnPackage = uri.startsWith('package:poker_engine/');
        final isAllowedDart = allowedDartLibraries.contains(uri);
        if (!isRelative && !isOwnPackage && !isAllowedDart) {
          problems.add('${file.path} importe $uri');
        }
      }
      if (source.contains('DateTime.now') || source.contains('Stopwatch')) {
        problems.add('${file.path} lit l’horloge système');
      }
    }
    expect(problems, isEmpty);
  });

  test(
    'aucune dépendance dans pubspec.yaml (hors outils de développement)',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(
        RegExp(r'^dependencies:', multiLine: true).hasMatch(pubspec),
        isFalse,
      );
    },
  );
}
