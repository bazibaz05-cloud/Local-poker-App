/// Noms de transport des types du moteur (cartes, tours, statuts, actions).
///
/// Le moteur garde ses énumérations Dart ; le réseau utilise des noms stables
/// définis ici, pour que renommer un identifiant Dart ne casse pas le
/// protocole.
library;

import 'package:poker_engine/poker_engine.dart';

import '../util/json_fields.dart';

/// Code de transport d'une carte (`As`, `Td`, `7c`).
String cardToWire(Card card) => card.code;

/// Lit une carte au format strict de transport (rang majuscule, couleur
/// minuscule).
Card cardFromWire(Object? value) {
  if (value is! String || !RegExp(r'^[2-9TJQKA][shdc]$').hasMatch(value)) {
    throw FormatException('Carte invalide : $value');
  }
  return Card.parse(value);
}

/// Liste de cartes vers le JSON.
List<String> cardsToWire(Iterable<Card> cards) => [
  for (final c in cards) cardToWire(c),
];

/// Lit une liste de cartes (sans doublon).
List<Card> cardsFromWire(JsonMap json, String key, {int maxLength = 7}) {
  final cards = json.reqList(key, cardFromWire, maxLength: maxLength);
  if (cards.toSet().length != cards.length) {
    throw FormatException('Champ « $key » : carte en double');
  }
  return cards;
}

/// Nom de transport d'un tour d'enchères.
String streetToWire(Street street) => street.name;

/// Lit un tour d'enchères.
Street streetFromWire(String wire) => Street.values.firstWhere(
  (s) => s.name == wire,
  orElse: () => throw FormatException('Tour inconnu : $wire'),
);

/// Phase d'une main, vue du réseau.
enum WirePhase {
  /// Enchères en cours.
  betting('betting'),

  /// Étape automatique en attente (cartes suivantes, abattage).
  waiting('waiting'),

  /// Main terminée.
  complete('complete');

  const WirePhase(this.wire);

  /// Nom de transport.
  final String wire;

  /// Conversion depuis la phase du moteur.
  static WirePhase fromEngine(HandPhase phase) => switch (phase) {
    HandPhase.notStarted || HandPhase.betting => betting,
    HandPhase.waitingAdvance => waiting,
    HandPhase.complete => complete,
  };

  /// Lit une phase.
  static WirePhase fromWire(String wire) => values.firstWhere(
    (p) => p.wire == wire,
    orElse: () => throw FormatException('Phase inconnue : $wire'),
  );
}

/// Nom de transport d'un statut de siège.
String seatStatusToWire(SeatStatus status) => status.name;

/// Lit un statut de siège.
SeatStatus seatStatusFromWire(String wire) => SeatStatus.values.firstWhere(
  (s) => s.name == wire,
  orElse: () => throw FormatException('Statut inconnu : $wire'),
);

/// Nom de transport d'une action (`allin` pour le tapis).
String actionKindToWire(ActionKind kind) =>
    kind == ActionKind.allIn ? 'allin' : kind.name;

/// Lit une action.
ActionKind actionKindFromWire(String wire) {
  if (wire == 'allin') return ActionKind.allIn;
  for (final k in ActionKind.values) {
    if (k != ActionKind.allIn && k.name == wire) return k;
  }
  throw FormatException('Action inconnue : $wire');
}

/// Nom de transport d'une catégorie de main.
String handCategoryToWire(HandCategory category) => category.name;

/// Lit une catégorie de main.
HandCategory handCategoryFromWire(String wire) =>
    HandCategory.values.firstWhere(
      (c) => c.name == wire,
      orElse: () => throw FormatException('Catégorie inconnue : $wire'),
    );

/// Lit une configuration de table envoyée par l'hôte.
TableConfig tableConfigFromWire(JsonMap json) {
  try {
    return TableConfig.fromJson(json);
  } on ConfigError catch (e) {
    throw FormatException('Configuration invalide : ${e.message}');
  }
}

/// Pot vers le JSON.
JsonMap potToWire(Pot pot) => {
  'amount': pot.amount,
  'eligible': pot.eligibleSeats,
};

/// Lit un pot.
Pot potFromWire(Object? item) {
  final json = jsonItem(item);
  return Pot(
    amount: json.reqInt('amount', min: 0),
    eligibleSeats: json.reqIntList('eligible', maxLength: 8),
  );
}
