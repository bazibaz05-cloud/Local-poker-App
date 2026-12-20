import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Carte', () {
    test('lecture et écriture du code compact', () {
      final card = Card.parse('As');
      expect(card.rank, Rank.ace);
      expect(card.suit, Suit.spades);
      expect(card.code, 'As');
      expect(Card.parse('td'), const Card(Rank.ten, Suit.diamonds));
      expect(Card.parse('7C').code, '7c');
    });

    test('liste de cartes, avec ou sans espaces', () {
      expect(Card.parseAll('As Kd 7c').map((c) => c.code), ['As', 'Kd', '7c']);
      expect(Card.parseAll('AsKd').length, 2);
      expect(Card.parseAll(''), isEmpty);
    });

    test('codes invalides refusés', () {
      expect(() => Card.parse('A'), throwsFormatException);
      expect(() => Card.parse('1s'), throwsFormatException);
      expect(() => Card.parse('Ax'), throwsFormatException);
      expect(() => Card.parseAll('AsK'), throwsFormatException);
    });

    test('index unique de 0 à 51, aller-retour', () {
      final indexes = Card.fullDeck.map((c) => c.index).toList();
      expect(indexes, List.generate(52, (i) => i));
      for (final c in Card.fullDeck) {
        expect(Card.fromIndex(c.index), c);
      }
      expect(() => Card.fromIndex(52), throwsRangeError);
    });

    test('noms en français', () {
      expect(Card.parse('As').labelFr, 'As de pique');
      expect(Card.parse('Qh').labelFr, 'Dame de cœur');
      expect(Card.parse('Tc').rank.display, '10');
      expect(Rank.queen.auFr, 'à la Dame');
      expect(Rank.ace.auFr, "à l'As");
      expect(Rank.king.auFr, 'au Roi');
      expect(Rank.ace.deFr, "d'As");
      expect(Rank.eight.deFr, 'de Huit');
      expect(Rank.jack.deFr, 'de Valets');
    });

    test('égalité par valeur', () {
      expect(Card.parse('Kh'), Card.parse('Kh'));
      expect(Card.parse('Kh').hashCode, Card.parse('Kh').hashCode);
      expect(Card.parse('Kh'), isNot(Card.parse('Kd')));
    });
  });

  group('Paquet', () {
    test('52 cartes distinctes après mélange', () {
      final deck = Deck.shuffled(Random(1));
      final drawn = deck.drawMany(52);
      expect(drawn.toSet().length, 52);
      expect(deck.remaining, 0);
      expect(deck.draw, throwsStateError);
    });

    test('mélange reproductible avec une graine', () {
      final a = Deck.shuffled(Random(42)).drawMany(52);
      final b = Deck.shuffled(Random(42)).drawMany(52);
      final c = Deck.shuffled(Random(43)).drawMany(52);
      expect(a, b);
      expect(a, isNot(c));
    });

    test('Random.secure() fonctionne', () {
      final drawn = Deck.shuffled(Random.secure()).drawMany(52);
      expect(drawn.toSet().length, 52);
    });

    test('ordre imposé et doublons refusés', () {
      final deck = Deck.fromOrder(Card.parseAll('As Kd'));
      expect(deck.draw(), Card.parse('As'));
      expect(deck.remaining, 1);
      expect(() => Deck.fromOrder(Card.parseAll('As As')), throwsArgumentError);
    });

    test('Fisher-Yates : répartition à peu près uniforme', () {
      // Pour chaque position, la carte d'index 0 doit y tomber environ une
      // fois sur 52. Tolérance large pour éviter les faux échecs.
      const trials = 52000;
      final counts = List<int>.filled(52, 0);
      final random = Random(7);
      for (var t = 0; t < trials; t++) {
        final list = List<int>.generate(52, (i) => i);
        fisherYatesShuffle(list, random);
        counts[list.indexOf(0)]++;
      }
      for (final c in counts) {
        expect(c, inInclusiveRange(800, 1200));
      }
      // Toutes les permutations de 3 éléments doivent apparaître de façon
      // équilibrée (biais classique des mélanges mal écrits).
      final perms = <String, int>{};
      for (var t = 0; t < 60000; t++) {
        final list = [0, 1, 2];
        fisherYatesShuffle(list, random);
        perms.update(list.join(), (v) => v + 1, ifAbsent: () => 1);
      }
      expect(perms.length, 6);
      for (final c in perms.values) {
        expect(c, inInclusiveRange(9400, 10600));
      }
    });
  });
}
