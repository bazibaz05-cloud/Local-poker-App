import '../cards/card.dart';

/// Catégorie d'une main de poker, de la plus faible à la plus forte.
enum HandCategory {
  /// Carte haute (rien).
  highCard('Carte haute'),

  /// Une paire.
  pair('Paire'),

  /// Deux paires.
  twoPair('Double paire'),

  /// Brelan (trois cartes de même rang).
  trips('Brelan'),

  /// Quinte (cinq rangs consécutifs).
  straight('Quinte'),

  /// Couleur (cinq cartes de même couleur).
  flush('Couleur'),

  /// Full (brelan + paire).
  fullHouse('Full'),

  /// Carré (quatre cartes de même rang).
  quads('Carré'),

  /// Quinte flush (quinte dans une seule couleur).
  straightFlush('Quinte flush');

  const HandCategory(this.nameFr);

  /// Nom français de la catégorie.
  final String nameFr;
}

/// Force d'une main : sa catégorie, ses rangs départageants et les cartes
/// qui la composent.
///
/// [value] est un entier directement comparable : plus il est grand, plus la
/// main est forte, et deux mains de même valeur sont exactement à égalité
/// (elles se partagent le pot). Codage : catégorie sur les bits 20 à 23, puis
/// jusqu'à cinq rangs départageants de 4 bits chacun, du plus important au
/// moins important.
final class HandRank implements Comparable<HandRank> {
  /// Crée une force de main à partir de sa valeur codée et de ses cartes.
  HandRank(this.value, List<Card> cards) : cards = List.unmodifiable(cards);

  /// Valeur codée, comparable.
  final int value;

  /// Les cartes qui forment la main (au plus cinq), de la plus importante à
  /// la moins importante (par exemple la paire, puis les kickers).
  final List<Card> cards;

  /// Catégorie de la main.
  HandCategory get category => HandCategory.values[value >> 20];

  /// Rangs départageants, du plus important au moins important.
  ///
  /// Pour une quinte ou une quinte flush, seul le rang de la carte la plus
  /// haute est donné (Cinq pour la roue A-2-3-4-5).
  List<Rank> get tiebreakers => [
    for (var i = 0; i < 5; i++)
      if ((value >> (16 - 4 * i)) & 0xF != 0)
        Rank.fromValue((value >> (16 - 4 * i)) & 0xF),
  ];

  /// Libellé français de la main, par exemple « Full aux Rois par les Dames ».
  String get labelFr {
    final t = tiebreakers;
    return switch (category) {
      HandCategory.straightFlush =>
        t.first == Rank.ace
            ? 'Quinte flush royale'
            : 'Quinte flush ${t.first.auFr}',
      HandCategory.quads => 'Carré ${t.first.deFr}',
      HandCategory.fullHouse =>
        'Full aux ${t[0].pluralFr} par les ${t[1].pluralFr}',
      HandCategory.flush => 'Couleur ${t.first.auFr}',
      HandCategory.straight => 'Quinte ${t.first.auFr}',
      HandCategory.trips => 'Brelan ${t.first.deFr}',
      HandCategory.twoPair =>
        'Double paire, ${t[0].pluralFr} et ${t[1].pluralFr}',
      HandCategory.pair => 'Paire ${t.first.deFr}',
      HandCategory.highCard => 'Hauteur ${t.first.nameFr}',
    };
  }

  /// Vrai si cette main bat strictement [other].
  bool beats(HandRank other) => value > other.value;

  /// Vrai si les deux mains sont exactement à égalité.
  bool ties(HandRank other) => value == other.value;

  @override
  int compareTo(HandRank other) => value.compareTo(other.value);

  @override
  String toString() => '$labelFr (${cards.join(' ')})';
}
