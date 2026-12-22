import 'package:poker_engine/poker_engine.dart';

/// Une combinaison expliquée : définition, exemple, cartes de l'exemple qui
/// la forment.
final class ComboInfo {
  /// Crée l'explication.
  const ComboInfo(this.name, this.short, this.long, this.example, this.used);

  /// Nom courant.
  final String name;

  /// Définition courte.
  final String short;

  /// Définition complète.
  final String long;

  /// Cinq cartes d'exemple (codes).
  final String example;

  /// Nombre de cartes de l'exemple qui forment la combinaison.
  final int used;

  /// Cartes de l'exemple.
  List<Card> get cards => Card.parseAll(example);
}

/// Les combinaisons, de la plus faible à la plus forte. Les neuf premières
/// suivent l'ordre de [HandCategory] ; la dixième est la quinte royale.
const combos = [
  ComboInfo(
    'Carte haute',
    "Rien d'assemblé : la plus forte carte compte.",
    "Aucune combinaison : c'est votre plus forte carte qui compte.",
    'As Jd 8c 6h 3s',
    1,
  ),
  ComboInfo(
    'Paire',
    'Deux cartes de même valeur.',
    'Deux cartes de même valeur.',
    '9s 9d Kc 7h 4s',
    2,
  ),
  ComboInfo(
    'Double paire',
    'Deux paires différentes.',
    'Deux paires différentes.',
    'Js Jd 5c 5h Ks',
    4,
  ),
  ComboInfo(
    'Brelan',
    'Trois cartes de même valeur.',
    'Trois cartes de même valeur.',
    '7s 7d 7c Kh 2s',
    3,
  ),
  ComboInfo(
    'Suite',
    'Cinq valeurs qui se suivent.',
    "Cinq cartes qui se suivent, peu importe l'enseigne.",
    '5s 6d 7c 8h 9s',
    5,
  ),
  ComboInfo(
    'Couleur',
    'Cinq cartes de la même enseigne.',
    'Cinq cartes de la même enseigne, par exemple cinq cœurs.',
    'Kh Th 8h 5h 2h',
    5,
  ),
  ComboInfo(
    'Full',
    'Un brelan et une paire.',
    'Un brelan et une paire ensemble.',
    'Ts Td Tc 4h 4s',
    5,
  ),
  ComboInfo(
    'Carré',
    'Quatre cartes de même valeur.',
    'Quatre cartes de même valeur.',
    'Qs Qd Qc Qh 6s',
    4,
  ),
  ComboInfo(
    'Quinte flush',
    'Une suite dans la même enseigne.',
    'Cinq cartes qui se suivent, toutes de la même enseigne. '
        "De dix à l'as, c'est la quinte royale.",
    '5c 6c 7c 8c 9c',
    5,
  ),
  ComboInfo(
    'Quinte royale',
    "La quinte flush du dix à l'as.",
    "La quinte flush du dix à l'as.",
    'Ts Js Qs Ks As',
    5,
  ),
];

/// Combinaison formée par mes cartes et la table.
final class MyCombo {
  MyCombo._(this.rank, this.used, this.shared);

  /// Lit la combinaison de [hole] avec [board]. À valeur égale, mes cartes
  /// sont choisies avant celles de la table.
  factory MyCombo.of(List<Card> hole, List<Card> board) {
    final rank = HandEvaluator.evaluate([...hole, ...board]);
    final used = rank.cards.take(switch (rank.category) {
      HandCategory.highCard => 0,
      HandCategory.pair => 2,
      HandCategory.twoPair || HandCategory.quads => 4,
      HandCategory.trips => 3,
      _ => 5,
    }).toSet();
    return MyCombo._(rank, used, used.isNotEmpty && !hole.any(used.contains));
  }

  /// Force de la main.
  final HandRank rank;

  /// Cartes qui forment la combinaison, sans les départages.
  final Set<Card> used;

  /// La combinaison est entièrement sur la table.
  final bool shared;

  /// Place dans [combos].
  int get level =>
      rank.category == HandCategory.straightFlush &&
          rank.tiebreakers.first == Rank.ace
      ? combos.length - 1
      : rank.category.index;

  /// Nom complet, avec une majuscule (« Suite au roi »).
  String get name => comboName(rank);
}

/// Nom d'une main dans les mots des maquettes.
String comboName(HandRank rank) {
  final t = rank.tiebreakers;
  String de(Rank r) => r.deFr.toLowerCase();
  String au(Rank r) => r.auFr.toLowerCase();
  String pl(Rank r) => r.pluralFr.toLowerCase();
  return switch (rank.category) {
    HandCategory.highCard => 'Carte haute : ${t.first.nameFr.toLowerCase()}',
    HandCategory.pair => 'Paire ${de(t.first)}',
    HandCategory.twoPair => 'Double paire, ${pl(t[0])} et ${pl(t[1])}',
    HandCategory.trips => 'Brelan ${de(t.first)}',
    HandCategory.straight => 'Suite ${au(t.first)}',
    HandCategory.flush => 'Couleur ${au(t.first)}',
    HandCategory.fullHouse => 'Full aux ${pl(t[0])} par les ${pl(t[1])}',
    HandCategory.quads => 'Carré ${de(t.first)}',
    HandCategory.straightFlush =>
      t.first == Rank.ace ? 'Quinte royale' : 'Quinte flush ${au(t.first)}',
  };
}
