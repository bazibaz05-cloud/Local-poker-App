import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test(
    'les 2 598 960 mains de 5 cartes : fréquences exactes et 7 462 classes',
    () {
      final counts = List<int>.filled(HandCategory.values.length, 0);
      final distinct = <int>{};
      final deck = Card.fullDeck;
      final five = List<Card>.filled(5, deck.first);
      var total = 0;
      for (var a = 0; a < 52; a++) {
        five[0] = deck[a];
        for (var b = a + 1; b < 52; b++) {
          five[1] = deck[b];
          for (var c = b + 1; c < 52; c++) {
            five[2] = deck[c];
            for (var d = c + 1; d < 52; d++) {
              five[3] = deck[d];
              for (var e = d + 1; e < 52; e++) {
                five[4] = deck[e];
                final v = HandEvaluator.strength(five);
                counts[v >> 20]++;
                distinct.add(v);
                total++;
              }
            }
          }
        }
      }
      expect(total, 2598960);
      expect(counts, [
        1302540, // carte haute
        1098240, // paire
        123552, // double paire
        54912, // brelan
        10200, // quinte
        5108, // couleur
        3744, // full
        624, // carré
        40, // quinte flush (dont 4 royales)
      ]);
      expect(distinct.length, 7462);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    '100 000 mains de 7 cartes : identique à la force brute (21 combinaisons)',
    () {
      final random = Random(2026);
      for (var i = 0; i < 100000; i++) {
        final hand = (Card.fullDeck.toList()..shuffle(random)).take(7).toList();
        final fast = HandEvaluator.strength(hand);
        final reference = referenceBest(hand);
        if (fast != reference) {
          fail(
            'Désaccord pour $hand : ${HandEvaluator.evaluate(hand)} '
            '($fast) contre référence $reference',
          );
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('6 cartes aussi (situation au turn)', () {
    final random = Random(6);
    for (var i = 0; i < 20000; i++) {
      final hand = (Card.fullDeck.toList()..shuffle(random)).take(6).toList();
      expect(HandEvaluator.strength(hand), referenceBest(hand));
    }
  });

  test('les cartes renvoyées redonnent la même force', () {
    final random = Random(9);
    for (var i = 0; i < 20000; i++) {
      final hand = (Card.fullDeck.toList()..shuffle(random)).take(7).toList();
      final rank = HandEvaluator.evaluate(hand);
      expect(rank.cards.length, 5);
      expect(rank.cards.toSet().length, 5);
      expect(hand.toSet().containsAll(rank.cards), isTrue);
      expect(HandEvaluator.strength(rank.cards), rank.value);
    }
  });
}
