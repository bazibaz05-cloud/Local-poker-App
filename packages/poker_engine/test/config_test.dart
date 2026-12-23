import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Jetons', () {
    test('découpage glouton avec la série par défaut', () {
      final set = ChipSet.standard;
      expect(set.unit, 1);
      expect(set.breakdown(1786).map((c) => (c.denomination.value, c.count)), [
        (1000, 1),
        (500, 1),
        (100, 2),
        (25, 3),
        (5, 2),
        (1, 1),
      ]);
      expect(set.chipCount(1786), 10);
      expect(set.breakdown(0), isEmpty);
      expect(set.breakdown(2000).single.count, 2);
    });

    test('couleurs par défaut', () {
      final names = {
        for (final d in ChipSet.standard.denominations) d.value: d.nameFr,
      };
      expect(names, {
        1000: 'jaune',
        500: 'violet',
        100: 'noir',
        25: 'vert',
        5: 'rouge',
        1: 'blanc',
      });
    });

    test('série personnalisée : unité = plus petite valeur', () {
      final set = ChipSet(const [
        ChipDenomination(value: 25, color: 0xFF00FF00, nameFr: 'vert'),
        ChipDenomination(value: 5, color: 0xFFFF0000, nameFr: 'rouge'),
        ChipDenomination(value: 100, color: 0xFF000000, nameFr: 'noir'),
      ]);
      expect(set.unit, 5);
      expect(set.denominations.map((d) => d.value), [100, 25, 5]);
      expect(set.breakdown(135).map((c) => c.count), [1, 1, 2]);
      expect(() => set.breakdown(7), throwsArgumentError);
      expect(() => set.breakdown(-5), throwsArgumentError);
    });

    test('séries invalides refusées', () {
      expect(() => ChipSet(const []), throwsA(isA<ConfigError>()));
      expect(
        () =>
            ChipSet(const [ChipDenomination(value: 0, color: 0, nameFr: 'x')]),
        throwsA(isA<ConfigError>()),
      );
      expect(
        () => ChipSet(const [
          ChipDenomination(value: 5, color: 0, nameFr: 'a'),
          ChipDenomination(value: 5, color: 1, nameFr: 'b'),
        ]),
        throwsA(isA<ConfigError>()),
      );
      // 25 n'est pas un multiple de 10 : 30 ne serait pas décomposable.
      expect(
        () => ChipSet(const [
          ChipDenomination(value: 10, color: 0, nameFr: 'a'),
          ChipDenomination(value: 25, color: 1, nameFr: 'b'),
        ]),
        throwsA(isA<ConfigError>()),
      );
    });
  });

  group('Configuration de table', () {
    test('la configuration par défaut est valide', () {
      final config = TableConfig();
      expect(config.validate(), isEmpty);
      expect(config.startingStack, 2000);
      expect(config.chipUnit, 1);
      expect(config.blindsIncrease, isFalse);
      expect(
        config
            .copyWith(levelDuration: const Duration(minutes: 10))
            .blindsIncrease,
        isTrue,
      );
    });

    test('erreurs détectées, en français', () {
      final config = TableConfig(
        startingStack: 15,
        maxPlayers: 9,
        blindStructure: BlindStructure(const [BlindLevel(30, 20)]),
        actionTimeout: const Duration(seconds: 2),
        timeBank: const Duration(minutes: 30),
        levelDuration: const Duration(seconds: 10),
      );
      final errors = config.validate();
      expect(errors, hasLength(6));
      expect(errors.join('\n'), contains('nombre de joueurs'));
      expect(errors.join('\n'), contains('petite blind dépasse'));
    });

    test('montants non multiples de l’unité de jeton', () {
      final config = TableConfig(
        startingStack: 1002,
        blindStructure: BlindStructure(const [BlindLevel(5, 12)]),
        chipSet: ChipSet(const [
          ChipDenomination(value: 5, color: 0, nameFr: 'rouge'),
          ChipDenomination(value: 25, color: 1, nameFr: 'vert'),
        ]),
      );
      final errors = config.validate();
      expect(errors, hasLength(2));
    });

    test('structure de blinds vide refusée, niveau borné', () {
      expect(() => BlindStructure(const []), throwsA(isA<ConfigError>()));
      final s = BlindStructure.standard;
      expect(s.levelAt(-3), s.levels.first);
      expect(s.levelAt(500), s.levels.last);
      expect(const BlindLevel(10, 20).toString(), '10/20');
    });

    test('aller-retour JSON', () {
      final config = TableConfig(
        startingStack: 3000,
        maxPlayers: 6,
        levelDuration: const Duration(minutes: 12),
        actionTimeout: const Duration(seconds: 45),
        timeBank: Duration.zero,
      );
      final text = jsonEncode(config.toJson());
      final back = TableConfig.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(back, config);
      final noLevels = TableConfig();
      expect(
        TableConfig.fromJson(
          jsonDecode(jsonEncode(noLevels.toJson())) as Map<String, Object?>,
        ),
        noLevels,
      );
    });

    test('designs débutant : autorisés par défaut, réglage transmis', () {
      final old = TableConfig().toJson()..remove('beginnerDesigns');
      expect(TableConfig.fromJson(old).beginnerDesigns, isTrue);
      final forbidden = TableConfig(beginnerDesigns: false);
      expect(TableConfig.fromJson(forbidden.toJson()), forbidden);
      expect(forbidden, isNot(TableConfig()));
      expect(forbidden.copyWith(maxPlayers: 4).beginnerDesigns, isFalse);
    });

    test('JSON incomplet ou mal typé : FormatException', () {
      final json = TableConfig().toJson()..['startingStack'] = 'beaucoup';
      expect(() => TableConfig.fromJson(json), throwsFormatException);
      final json2 = TableConfig().toJson()..remove('chips');
      expect(() => TableConfig.fromJson(json2), throwsFormatException);
    });
  });
}
