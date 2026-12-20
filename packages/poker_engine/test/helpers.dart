// Outils partagés par les tests du moteur.
import 'package:poker_engine/poker_engine.dart';

/// Raccourci : liste de cartes depuis un texte (`"As Kd"`).
List<Card> cards(String text) => Card.parseAll(text);

/// Paquet arrangé pour qu'une main distribue exactement les cartes voulues.
///
/// [dealOrder] est l'ordre de distribution (sièges à partir de la gauche du
/// bouton) ; les cartes privées non précisées et le reste du tableau sont
/// complétés avec des cartes inutilisées.
Deck stackedDeck({
  required List<int> dealOrder,
  Map<int, String> hole = const {},
  String board = '',
}) {
  final holeCards = {
    for (final e in hole.entries) e.key: Card.parseAll(e.value),
  };
  final boardCards = Card.parseAll(board);
  final used = {...holeCards.values.expand((c) => c), ...boardCards};
  final rest = Card.fullDeck.where((c) => !used.contains(c)).toList();
  var next = 0;
  Card filler() => rest[next++];

  final dealt = <int, List<Card>>{
    for (final seat in dealOrder) seat: holeCards[seat] ?? [filler(), filler()],
  };
  final order = <Card>[
    for (var round = 0; round < 2; round++)
      for (final seat in dealOrder) dealt[seat]![round],
  ];
  final fullBoard = [...boardCards];
  while (fullBoard.length < 5) {
    fullBoard.add(filler());
  }
  order
    ..addAll(fullBoard)
    ..addAll(rest.sublist(next));
  return Deck.fromOrder(order);
}

/// Crée et démarre une main de test.
///
/// [stacks] donne le tapis de chaque siège (0 = siège vide). Par défaut, les
/// blinds suivent les règles de la première main à partir de [button].
HandEngine startHand({
  required List<int> stacks,
  int button = 0,
  int? smallBlind,
  int? bigBlind,
  bool deadSmallBlind = false,
  BlindLevel blinds = const BlindLevel(10, 20),
  int chipUnit = 1,
  Map<int, String> hole = const {},
  String board = '',
  List<GameEvent>? eventsOut,
}) {
  final active = [for (final s in stacks) s > 0];
  final seats = [
    for (var i = 0; i < stacks.length; i++)
      if (stacks[i] > 0) i,
  ];
  int sb;
  int bb;
  if (smallBlind != null && bigBlind != null) {
    sb = smallBlind;
    bb = bigBlind;
  } else {
    final positions = PositionRules.firstHand(button: button, active: active);
    sb = positions.smallBlind!;
    bb = positions.bigBlind;
  }
  final hand = HandEngine(
    handNumber: 1,
    entrants: [
      for (final s in seats)
        HandEntrant(seat: s, playerId: 'p$s', stack: stacks[s]),
    ],
    seatCount: stacks.length,
    buttonSeat: button,
    smallBlindSeat: deadSmallBlind ? null : sb,
    bigBlindSeat: bb,
    blinds: blinds,
    chipUnit: chipUnit,
    deck: stackedDeck(
      dealOrder: clockwiseFrom(button, seats, stacks.length),
      hole: hole,
      board: board,
    ),
  );
  final events = hand.start();
  eventsOut?.addAll(events);
  return hand;
}

/// Fait avancer la main tant qu'elle attend une étape automatique.
List<GameEvent> advanceAll(HandEngine hand) {
  final events = <GameEvent>[];
  while (hand.phase == HandPhase.waitingAdvance) {
    events.addAll(hand.advance());
  }
  return events;
}

/// Tapis de chaque siège de la main.
Map<int, int> stacksOf(HandEngine hand) => {
  for (final p in hand.players) p.seat: p.stack,
};

/// Évaluateur de référence, volontairement naïf et indépendant de
/// [HandEvaluator] : il n'évalue que 5 cartes exactement.
int referenceStrength5(List<Card> five) {
  assert(five.length == 5);
  final ranks = five.map((c) => c.rank.value).toList()..sort((a, b) => b - a);
  final isFlush = five.every((c) => c.suit == five.first.suit);
  final distinct = ranks.toSet().toList()..sort((a, b) => b - a);
  var straightHigh = 0;
  if (distinct.length == 5) {
    if (distinct.first - distinct.last == 4) {
      straightHigh = distinct.first;
    } else if (distinct.first == 14 && distinct[1] == 5 && distinct.last == 2) {
      straightHigh = 5; // roue A-2-3-4-5
    }
  }
  // Rangs groupés : d'abord par nombre d'exemplaires, puis par rang.
  final counts = <int, int>{};
  for (final r in ranks) {
    counts[r] = (counts[r] ?? 0) + 1;
  }
  final groups = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]! - counts[a]!;
      return byCount != 0 ? byCount : b - a;
    });
  final pattern = groups.map((r) => counts[r]!).toList();

  int encode(HandCategory c, List<int> rs) {
    var v = c.index << 20;
    for (var i = 0; i < 5; i++) {
      v |= (i < rs.length ? rs[i] : 0) << (16 - 4 * i);
    }
    return v;
  }

  if (straightHigh > 0 && isFlush) {
    return encode(HandCategory.straightFlush, [straightHigh]);
  }
  if (pattern.first == 4) return encode(HandCategory.quads, groups);
  if (pattern.length == 2 && pattern.first == 3) {
    return encode(HandCategory.fullHouse, groups);
  }
  if (isFlush) return encode(HandCategory.flush, ranks);
  if (straightHigh > 0) return encode(HandCategory.straight, [straightHigh]);
  if (pattern.first == 3) return encode(HandCategory.trips, groups);
  if (pattern.first == 2 && pattern[1] == 2) {
    return encode(HandCategory.twoPair, groups);
  }
  if (pattern.first == 2) return encode(HandCategory.pair, groups);
  return encode(HandCategory.highCard, ranks);
}

/// Meilleure main par force brute : maximum de [referenceStrength5] sur
/// toutes les combinaisons de 5 cartes.
int referenceBest(List<Card> hand) {
  var best = -1;
  final n = hand.length;
  for (var a = 0; a < n; a++) {
    for (var b = a + 1; b < n; b++) {
      for (var c = b + 1; c < n; c++) {
        for (var d = c + 1; d < n; d++) {
          for (var e = d + 1; e < n; e++) {
            final v = referenceStrength5([
              hand[a],
              hand[b],
              hand[c],
              hand[d],
              hand[e],
            ]);
            if (v > best) best = v;
          }
        }
      }
    }
  }
  return best;
}
