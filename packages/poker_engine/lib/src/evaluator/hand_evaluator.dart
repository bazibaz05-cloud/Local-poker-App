import '../cards/card.dart';
import 'hand_rank.dart';

/// Évaluateur de mains de poker.
///
/// Il trouve directement la meilleure main de cinq cartes parmi celles
/// données (de 1 à 7 en pratique : 2 cartes privées + jusqu'à 5 cartes
/// communes), sans tester les 21 combinaisons une par une et sans table
/// précalculée. Le principe :
/// - on compte les cartes par rang et on construit un masque binaire des
///   rangs présents pour chaque couleur ;
/// - on teste les catégories de la plus forte à la plus faible ;
/// - la quinte est détectée sur un masque de rangs, l'As comptant aussi pour 1
///   (la « roue » A-2-3-4-5).
abstract final class HandEvaluator {
  /// Évalue les cartes et renvoie la force complète de la meilleure main
  /// (valeur, cartes utilisées, libellé).
  static HandRank evaluate(Iterable<Card> cards) {
    final list = cards.toList(growable: false);
    final value = strength(list);
    return HandRank(value, _pickCards(value, list));
  }

  /// Évalue les cartes et renvoie seulement la valeur codée de la meilleure
  /// main (voir [HandRank.value]). Version rapide, sans allocation de
  /// [HandRank].
  static int strength(List<Card> cards) {
    if (cards.isEmpty) {
      throw ArgumentError('Aucune carte à évaluer.');
    }
    final counts = List<int>.filled(15, 0);
    final suitMasks = List<int>.filled(4, 0);
    final suitCounts = List<int>.filled(4, 0);
    var rankMask = 0;
    for (final card in cards) {
      final r = card.rank.value;
      final s = card.suit.index;
      final bit = 1 << r;
      if (suitMasks[s] & bit != 0) {
        throw ArgumentError('Carte en double : $card');
      }
      counts[r]++;
      suitMasks[s] |= bit;
      suitCounts[s]++;
      rankMask |= bit;
    }

    // 1. Quinte flush : la meilleure quinte parmi les couleurs d'au moins 5 cartes.
    var best = -1;
    for (var s = 0; s < 4; s++) {
      if (suitCounts[s] >= 5) {
        final high = straightHigh(suitMasks[s]);
        if (high > 0) {
          final v = _encode(HandCategory.straightFlush, high, 0, 0, 0, 0);
          if (v > best) best = v;
        }
      }
    }
    if (best >= 0) return best;

    // Regroupement des rangs selon leur nombre d'exemplaires (du plus haut au plus bas).
    var quad = 0;
    var trip1 = 0;
    var trip2 = 0;
    var pair1 = 0;
    var pair2 = 0;
    for (var r = 14; r >= 2; r--) {
      switch (counts[r]) {
        case 4:
          if (quad == 0) quad = r;
        case 3:
          if (trip1 == 0) {
            trip1 = r;
          } else if (trip2 == 0) {
            trip2 = r;
          }
        case 2:
          if (pair1 == 0) {
            pair1 = r;
          } else if (pair2 == 0) {
            pair2 = r;
          }
      }
    }

    // 2. Carré + meilleur kicker (n'importe quel autre rang).
    if (quad != 0) {
      return _encode(
        HandCategory.quads,
        quad,
        _highestExcept(rankMask, quad, 0),
        0,
        0,
        0,
      );
    }

    // 3. Full : le meilleur brelan + la meilleure paire (un second brelan compte comme paire).
    if (trip1 != 0 && (trip2 != 0 || pair1 != 0)) {
      final pairPart = trip2 > pair1 ? trip2 : pair1;
      return _encode(HandCategory.fullHouse, trip1, pairPart, 0, 0, 0);
    }

    // 4. Couleur : les cinq plus hautes cartes de la meilleure couleur.
    for (var s = 0; s < 4; s++) {
      if (suitCounts[s] >= 5) {
        final top = _topRanks(suitMasks[s], 5);
        final v = _encode(
          HandCategory.flush,
          top[0],
          top[1],
          top[2],
          top[3],
          top[4],
        );
        if (v > best) best = v;
      }
    }
    if (best >= 0) return best;

    // 5. Quinte.
    final high = straightHigh(rankMask);
    if (high > 0) {
      return _encode(HandCategory.straight, high, 0, 0, 0, 0);
    }

    // 6. Brelan + deux kickers.
    if (trip1 != 0) {
      final k = _topRanks(rankMask & ~(1 << trip1), 2);
      return _encode(HandCategory.trips, trip1, k[0], k[1], 0, 0);
    }

    // 7. Double paire + un kicker (qui peut venir d'une troisième paire).
    if (pair2 != 0) {
      return _encode(
        HandCategory.twoPair,
        pair1,
        pair2,
        _highestExcept(rankMask, pair1, pair2),
        0,
        0,
      );
    }
    // 8. Paire + trois kickers.
    if (pair1 != 0) {
      final k = _topRanks(rankMask & ~(1 << pair1), 3);
      return _encode(HandCategory.pair, pair1, k[0], k[1], k[2], 0);
    }

    // 9. Carte haute : les cinq plus hautes cartes.
    final top = _topRanks(rankMask, 5);
    return _encode(
      HandCategory.highCard,
      top[0],
      top[1],
      top[2],
      top[3],
      top[4],
    );
  }

  /// Rang de la carte la plus haute de la meilleure quinte contenue dans le
  /// masque de rangs [mask] (bit `r` = rang `r` présent), ou 0 s'il n'y en a pas.
  ///
  /// L'As (bit 14) compte aussi comme 1 : la roue A-2-3-4-5 renvoie 5.
  static int straightHigh(int mask) {
    var m = mask;
    if (m & (1 << 14) != 0) m |= 1 << 1;
    for (var high = 14; high >= 5; high--) {
      if ((m >> (high - 4)) & 0x1F == 0x1F) return high;
    }
    return 0;
  }

  /// Code une main : catégorie puis cinq rangs (0 = absent).
  static int _encode(
    HandCategory category,
    int r1,
    int r2,
    int r3,
    int r4,
    int r5,
  ) =>
      (category.index << 20) |
      (r1 << 16) |
      (r2 << 12) |
      (r3 << 8) |
      (r4 << 4) |
      r5;

  /// Les [count] rangs les plus hauts présents dans [mask] (complété par des 0).
  static List<int> _topRanks(int mask, int count) {
    final result = List<int>.filled(count, 0);
    var found = 0;
    for (var r = 14; r >= 2 && found < count; r--) {
      if (mask & (1 << r) != 0) result[found++] = r;
    }
    return result;
  }

  /// Rang le plus haut présent dans [mask], autre que [a] et [b] (0 si aucun).
  static int _highestExcept(int mask, int a, int b) {
    for (var r = 14; r >= 2; r--) {
      if (r != a && r != b && mask & (1 << r) != 0) return r;
    }
    return 0;
  }

  /// Retrouve les cartes réelles qui composent la main de valeur [value].
  static List<Card> _pickCards(int value, List<Card> cards) {
    final category = HandCategory.values[value >> 20];
    final ranks = [
      for (var i = 0; i < 5; i++)
        if ((value >> (16 - 4 * i)) & 0xF != 0) (value >> (16 - 4 * i)) & 0xF,
    ];
    switch (category) {
      case HandCategory.straightFlush:
        for (final suit in Suit.values) {
          final suited = cards.where((c) => c.suit == suit).toList();
          if (suited.length < 5) continue;
          final mask = suited.fold(0, (m, c) => m | (1 << c.rank.value));
          if (straightHigh(mask) == ranks.first) {
            return _straightCards(suited, ranks.first);
          }
        }
        throw StateError('Quinte flush introuvable.');
      case HandCategory.flush:
        for (final suit in Suit.values) {
          final suited = cards.where((c) => c.suit == suit).toList()
            ..sort((a, b) => b.rank.value - a.rank.value);
          if (suited.length < 5) continue;
          final top = suited.take(5).toList();
          var same = true;
          for (var i = 0; i < 5; i++) {
            if (top[i].rank.value != ranks[i]) same = false;
          }
          if (same) return top;
        }
        throw StateError('Couleur introuvable.');
      case HandCategory.straight:
        return _straightCards(cards, ranks.first);
      case HandCategory.quads ||
          HandCategory.fullHouse ||
          HandCategory.trips ||
          HandCategory.twoPair ||
          HandCategory.pair ||
          HandCategory.highCard:
        final multiplicities = switch (category) {
          HandCategory.quads => const [4, 1],
          HandCategory.fullHouse => const [3, 2],
          HandCategory.trips => const [3, 1, 1],
          HandCategory.twoPair => const [2, 2, 1],
          HandCategory.pair => const [2, 1, 1, 1],
          _ => const [1, 1, 1, 1, 1],
        };
        final result = <Card>[];
        for (var i = 0; i < ranks.length; i++) {
          result.addAll(
            cards
                .where((c) => c.rank.value == ranks[i])
                .take(multiplicities[i]),
          );
        }
        return result;
    }
  }

  /// Une carte par rang de la quinte qui se termine à [high], de la plus
  /// haute à la plus basse (l'As joue le rôle du 1 dans la roue).
  static List<Card> _straightCards(Iterable<Card> pool, int high) => [
    for (var r = high; r > high - 5; r--)
      pool.firstWhere((c) => c.rank.value == (r == 1 ? 14 : r)),
  ];
}
