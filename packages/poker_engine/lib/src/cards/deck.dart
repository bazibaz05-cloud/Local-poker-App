import 'dart:math';

import 'card.dart';

/// Mélange une liste en place avec l'algorithme de Fisher-Yates.
///
/// On parcourt la liste de la fin vers le début et on échange chaque élément
/// avec un élément tiré uniformément parmi ceux qui le précèdent (lui compris).
/// Avec un générateur uniforme comme `Random.secure()`, chaque permutation a
/// exactement la même probabilité.
void fisherYatesShuffle<T>(List<T> list, Random random) {
  for (var i = list.length - 1; i > 0; i--) {
    final j = random.nextInt(i + 1);
    final tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
  }
}

/// Paquet de cartes dans lequel on tire les cartes une à une, par le dessus.
///
/// Il n'y a pas de « brûlage » de cartes : avec un mélange sécurisé, cette
/// tradition physique n'apporte rien et compliquerait les tests.
final class Deck {
  Deck._(this._cards);

  /// Paquet complet de 52 cartes mélangé avec [random].
  ///
  /// En production, l'hôte passe `Random.secure()`.
  factory Deck.shuffled(Random random) {
    final cards = Card.fullDeck.toList();
    fisherYatesShuffle(cards, random);
    return Deck._(cards);
  }

  /// Paquet dont l'ordre est imposé (la première carte est sur le dessus).
  ///
  /// Sert surtout aux tests. Le paquet peut être partiel mais ne doit pas
  /// contenir de doublon.
  factory Deck.fromOrder(Iterable<Card> order) {
    final cards = order.toList();
    if (cards.toSet().length != cards.length) {
      throw ArgumentError('Le paquet contient des cartes en double.');
    }
    return Deck._(cards);
  }

  final List<Card> _cards;
  int _next = 0;

  /// Nombre de cartes restantes.
  int get remaining => _cards.length - _next;

  /// Tire la carte du dessus.
  Card draw() {
    if (_next >= _cards.length) {
      throw StateError('Le paquet est vide.');
    }
    return _cards[_next++];
  }

  /// Tire [count] cartes.
  List<Card> drawMany(int count) => [for (var i = 0; i < count; i++) draw()];
}
