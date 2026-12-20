import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

HandRank eval(String text) => HandEvaluator.evaluate(cards(text));

void main() {
  group('Catégories (7 cartes)', () {
    final cases = <String, (HandCategory, String)>{
      'As Ks Qs Js Ts 2d 3c': (
        HandCategory.straightFlush,
        'Quinte flush royale',
      ),
      '9h 8h 7h 6h 5h Ad Ac': (
        HandCategory.straightFlush,
        'Quinte flush au Neuf',
      ),
      'Ad 2d 3d 4d 5d Kc Kh': (
        HandCategory.straightFlush,
        'Quinte flush au Cinq',
      ),
      'Kc Kd Kh Ks 2c 3d 9h': (HandCategory.quads, 'Carré de Rois'),
      'Ac Ad Ah As 2c 3d 9h': (HandCategory.quads, "Carré d'As"),
      'Kc Kd Kh Qs Qc 3d 9h': (
        HandCategory.fullHouse,
        'Full aux Rois par les Dames',
      ),
      'Ah Kh 9h 5h 2h Kd Qc': (HandCategory.flush, "Couleur à l'As"),
      'Qd Td 8d 5d 3d Kc Ah': (HandCategory.flush, 'Couleur à la Dame'),
      'Ah Kd Qc Js Th 2d 3c': (HandCategory.straight, "Quinte à l'As"),
      'Ah 2d 3c 4s 5h Kd 9c': (HandCategory.straight, 'Quinte au Cinq'),
      '9c 9d 9h As Kd 2c 4h': (HandCategory.trips, 'Brelan de Neuf'),
      'Jc Jd 4h 4s Ad 2c 7h': (
        HandCategory.twoPair,
        'Double paire, Valets et Quatre',
      ),
      'Ac Ad 7h 5s 3d 2c 9h': (HandCategory.pair, "Paire d'As"),
      'Ac Qd 9h 7s 5d 3c 2h': (HandCategory.highCard, 'Hauteur As'),
    };
    cases.forEach((text, expected) {
      test('${expected.$2} ← $text', () {
        final rank = eval(text);
        expect(rank.category, expected.$1);
        expect(rank.labelFr, expected.$2);
        expect(rank.cards.length, 5);
      });
    });
  });

  group('Ordre des catégories', () {
    test('chaque catégorie bat la précédente', () {
      final ordered = [
        'Ac Qd 9h 7s 5d 3c 2h', // carte haute
        'Ac Ad 7h 5s 3d 2c 9h', // paire
        'Jc Jd 4h 4s Ad 2c 7h', // double paire
        '9c 9d 9h As Kd 2c 4h', // brelan
        'Ah 2d 3c 4s 5h Kd 9c', // quinte (la plus faible)
        'Qd Td 8d 5d 3d Kc Ah', // couleur
        '2c 2d 2h 3s 3c 4d 9h', // full (le plus faible)
        '2c 2d 2h 2s 3c 4d 9h', // carré (le plus faible)
        'Ad 2d 3d 4d 5d Kc Kh', // quinte flush (la plus faible)
      ].map(eval).toList();
      for (var i = 1; i < ordered.length; i++) {
        expect(
          ordered[i].beats(ordered[i - 1]),
          isTrue,
          reason: '${ordered[i]} doit battre ${ordered[i - 1]}',
        );
      }
    });

    test('couleur bat quinte, full bat couleur', () {
      expect(
        eval('Ah Kh 9h 5h 2h Kd Qc').beats(eval('Ah Kd Qc Js Th 2d 3c')),
        isTrue,
      );
      expect(
        eval('2c 2d 2h 3s 3c 4d 9h').beats(eval('Ah Kh 9h 5h 2h Kd Qc')),
        isTrue,
      );
    });

    test('quinte flush bat un carré présent dans les mêmes cartes', () {
      final rank = eval('9h 8h 7h 6h 5h 9c 9d');
      expect(rank.category, HandCategory.straightFlush);
    });
  });

  group('Cas particuliers', () {
    test('la roue est la plus petite quinte', () {
      final wheel = eval('Ah 2d 3c 4s 5h 9d Jc');
      final six = eval('2d 3c 4s 5h 6h 9d Jc');
      expect(wheel.tiebreakers, [Rank.five]);
      expect(six.beats(wheel), isTrue);
    });

    test('pas de quinte « qui tourne » (Q-K-A-2-3)', () {
      expect(eval('Qh Kd Ac 2s 3h 8d 9c').category, HandCategory.highCard);
    });

    test('quinte de six cartes consécutives : la plus haute', () {
      expect(eval('4h 5d 6c 7s 8h 9d Kc').tiebreakers, [Rank.nine]);
    });

    test('couleur de six cartes : les cinq plus hautes', () {
      final rank = eval('Ah Kh 9h 5h 3h 2h Qc');
      expect(rank.tiebreakers, [
        Rank.ace,
        Rank.king,
        Rank.nine,
        Rank.five,
        Rank.three,
      ]);
    });

    test('deux brelans font un full avec le plus haut', () {
      final rank = eval('Kc Kd Kh 7s 7c 7d 2h');
      expect(rank.category, HandCategory.fullHouse);
      expect(rank.tiebreakers, [Rank.king, Rank.seven]);
    });

    test('brelan + deux paires : full avec la meilleure paire', () {
      final rank = eval('5c 5d 5h Qs Qc 9d 9h');
      expect(rank.labelFr, 'Full aux Cinq par les Dames');
    });

    test('les cartes choisies forment bien la main', () {
      final rank = eval('Kc Kd Kh Qs Qc 3d 9h');
      expect(rank.cards.map((c) => c.rank), [
        Rank.king,
        Rank.king,
        Rank.king,
        Rank.queen,
        Rank.queen,
      ]);
      final straight = eval('Ah 2d 3c 4s 5h Kd 9c');
      expect(straight.cards.map((c) => c.code), ['5h', '4s', '3c', '2d', 'Ah']);
      final flush = eval('Ah Kh 9h 5h 3h 2h Qc');
      expect(flush.cards.every((c) => c.suit == Suit.hearts), isTrue);
    });

    test('moins de 5 cartes (main de départ)', () {
      expect(eval('As Ad').labelFr, "Paire d'As");
      expect(eval('As Kd').labelFr, 'Hauteur As');
      expect(eval('As Kd').cards.length, 2);
    });

    test('carte en double ou liste vide refusées', () {
      expect(() => eval('As As Kd'), throwsArgumentError);
      expect(() => HandEvaluator.evaluate(const []), throwsArgumentError);
    });
  });
}
