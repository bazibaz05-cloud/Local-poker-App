/// Cartes à jouer : couleurs, rangs et cartes.
library;

/// Couleur d'une carte.
enum Suit {
  /// Pique.
  spades('s', '♠', 'pique'),

  /// Cœur.
  hearts('h', '♥', 'cœur'),

  /// Carreau.
  diamonds('d', '♦', 'carreau'),

  /// Trèfle.
  clubs('c', '♣', 'trèfle');

  const Suit(this.code, this.symbol, this.nameFr);

  /// Code d'une lettre utilisé dans le protocole (`s`, `h`, `d`, `c`).
  final String code;

  /// Symbole Unicode affiché à l'écran.
  final String symbol;

  /// Nom français (« pique », « cœur »…).
  final String nameFr;

  /// Vrai pour les couleurs rouges (cœur et carreau).
  bool get isRed => this == hearts || this == diamonds;

  /// Retrouve une couleur à partir de son code d'une lettre.
  static Suit fromCode(String code) {
    for (final suit in values) {
      if (suit.code == code) return suit;
    }
    throw FormatException('Couleur inconnue : "$code"');
  }
}

/// Rang d'une carte, du Deux à l'As.
///
/// La valeur numérique va de 2 à 14 : l'As vaut 14 (il vaut aussi 1 dans la
/// quinte « roue » A-2-3-4-5, ce que gère l'évaluateur).
enum Rank {
  /// Deux.
  two(2, '2', 'Deux', 'Deux'),

  /// Trois.
  three(3, '3', 'Trois', 'Trois'),

  /// Quatre.
  four(4, '4', 'Quatre', 'Quatre'),

  /// Cinq.
  five(5, '5', 'Cinq', 'Cinq'),

  /// Six.
  six(6, '6', 'Six', 'Six'),

  /// Sept.
  seven(7, '7', 'Sept', 'Sept'),

  /// Huit.
  eight(8, '8', 'Huit', 'Huit'),

  /// Neuf.
  nine(9, '9', 'Neuf', 'Neuf'),

  /// Dix.
  ten(10, 'T', 'Dix', 'Dix'),

  /// Valet.
  jack(11, 'J', 'Valet', 'Valets'),

  /// Dame.
  queen(12, 'Q', 'Dame', 'Dames'),

  /// Roi.
  king(13, 'K', 'Roi', 'Rois'),

  /// As.
  ace(14, 'A', 'As', 'As');

  const Rank(this.value, this.code, this.nameFr, this.pluralFr);

  /// Valeur numérique (2 à 14).
  final int value;

  /// Code d'un caractère utilisé dans le protocole (`2`…`9`, `T`, `J`, `Q`, `K`, `A`).
  final String code;

  /// Nom français au singulier (« Roi »).
  final String nameFr;

  /// Nom français au pluriel (« Rois »).
  final String pluralFr;

  /// Texte court affiché sur une carte (« 10 » plutôt que « T »).
  String get display => this == ten ? '10' : code;

  /// Forme « au Roi », « à la Dame », « à l'As » (quinte, couleur).
  String get auFr => switch (this) {
    queen => 'à la Dame',
    ace => "à l'As",
    _ => 'au $nameFr',
  };

  /// Forme « de Rois », « d'As » (paire, brelan, carré).
  String get deFr => this == ace ? "d'As" : 'de $pluralFr';

  /// Retrouve un rang à partir de sa valeur numérique (2 à 14).
  static Rank fromValue(int value) {
    if (value < 2 || value > 14) {
      throw RangeError.range(value, 2, 14, 'value');
    }
    return values[value - 2];
  }

  /// Retrouve un rang à partir de son code d'un caractère.
  static Rank fromCode(String code) {
    for (final rank in values) {
      if (rank.code == code) return rank;
    }
    throw FormatException('Rang inconnu : "$code"');
  }
}

/// Une carte à jouer, immuable.
///
/// Codage compact : rang puis couleur, par exemple `As` (as de pique),
/// `Td` (dix de carreau), `7c` (sept de trèfle).
final class Card implements Comparable<Card> {
  /// Crée une carte.
  const Card(this.rank, this.suit);

  /// Carte correspondant à un index de 0 à 51 (voir [index]).
  factory Card.fromIndex(int index) {
    RangeError.checkValueInInterval(index, 0, 51, 'index');
    return fullDeck[index];
  }

  /// Lit une carte depuis son code (`As`, `td`, `7C`…). La casse est ignorée.
  factory Card.parse(String text) {
    final t = text.trim();
    if (t.length != 2) {
      throw FormatException('Carte invalide : "$text"');
    }
    return Card(
      Rank.fromCode(t[0].toUpperCase()),
      Suit.fromCode(t[1].toLowerCase()),
    );
  }

  /// Lit une liste de cartes séparées par des espaces (`"As Kd 7c"`).
  ///
  /// Les cartes collées sont aussi acceptées (`"AsKd"`).
  static List<Card> parseAll(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), '');
    if (compact.length.isOdd) {
      throw FormatException('Liste de cartes invalide : "$text"');
    }
    return [
      for (var i = 0; i < compact.length; i += 2)
        Card.parse(compact.substring(i, i + 2)),
    ];
  }

  /// Les 52 cartes, dans l'ordre de leur [index].
  static final List<Card> fullDeck = List.unmodifiable([
    for (final rank in Rank.values)
      for (final suit in Suit.values) Card(rank, suit),
  ]);

  /// Rang de la carte.
  final Rank rank;

  /// Couleur de la carte.
  final Suit suit;

  /// Index unique de 0 à 51 : `(rang - 2) × 4 + couleur`.
  int get index => (rank.value - 2) * 4 + suit.index;

  /// Code compact (`As`).
  String get code => '${rank.code}${suit.code}';

  /// Nom complet en français (« As de pique », « Dame de cœur »).
  String get labelFr => '${rank.nameFr} de ${suit.nameFr}';

  @override
  bool operator ==(Object other) =>
      other is Card && other.rank == rank && other.suit == suit;

  @override
  int get hashCode => index;

  @override
  int compareTo(Card other) => index - other.index;

  @override
  String toString() => code;
}
