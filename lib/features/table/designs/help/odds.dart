import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

/// Ce qu'il faut pour estimer des chances : seulement ce que le joueur voit.
typedef OddsQuery = ({
  List<Card> hole,
  List<Card> board,
  int opponents,
  int samples,
  int seed,
});

/// Chances de ma main.
final class Odds {
  /// Crée les chances.
  const Odds({
    required this.win,
    required this.tie,
    required this.finals,
    required this.outs,
  });

  /// Chances de gagner seul contre des mains prises au hasard.
  final double win;

  /// Chances de partager le pot.
  final double tie;

  /// Chances de finir avec chaque combinaison, dans l'ordre de
  /// [HandCategory].
  final List<double> finals;

  /// Cartes qui améliorent la main dès la prochaine, par combinaison obtenue.
  final Map<HandCategory, List<Card>> outs;
}

/// Calcule les chances de [q].
///
/// Dès le flop, les combinaisons finales sont comptées exactement ; avant,
/// elles sont estimées sur les mêmes tirages que les chances de gagner.
/// Dure quelques dizaines de millisecondes : à lancer hors du fil d'affichage.
Odds computeOdds(OddsQuery q) {
  final known = {...q.hole, ...q.board};
  final deck = [
    for (final c in Card.fullDeck)
      if (!known.contains(c)) c,
  ];
  final (:win, :tie, :counts) = _simulate(q, deck);
  final finals = q.board.length < 3 ? counts : _enumerate(q, deck);
  final total = finals.fold(0, (a, b) => a + b);
  return Odds(
    win: win,
    tie: tie,
    finals: [for (final c in finals) total == 0 ? 0 : c / total],
    outs: _outs(q, deck),
  );
}

int _category(int strength) => strength >> 20;

({double win, double tie, List<int> counts}) _simulate(
  OddsQuery q,
  List<Card> deck,
) {
  final random = Random(q.seed);
  final cards = [...deck];
  final missing = 5 - q.board.length;
  final drawn = missing + 2 * q.opponents;
  final counts = List.filled(HandCategory.values.length, 0);
  // Mes sept cartes, puis celles d'un adversaire (deux cartes et la table).
  final mine = [...q.hole, ...q.board, ...cards.take(missing)];
  final theirs = [...mine];
  var wins = 0;
  var ties = 0;
  // Sans inconnue, un seul tirage suffit.
  final samples = drawn == 0 ? 1 : q.samples;
  for (var n = 0; n < samples; n++) {
    for (var i = 0; i < drawn; i++) {
      final j = i + random.nextInt(cards.length - i);
      final c = cards[i];
      cards[i] = cards[j];
      cards[j] = c;
    }
    for (var i = 0; i < missing; i++) {
      final at = 2 + q.board.length + i;
      mine[at] = theirs[at] = cards[i];
    }
    final me = HandEvaluator.strength(mine);
    counts[_category(me)]++;
    var beaten = false;
    var tied = false;
    for (var o = 0; o < q.opponents && !beaten; o++) {
      theirs[0] = cards[missing + 2 * o];
      theirs[1] = cards[missing + 2 * o + 1];
      final other = HandEvaluator.strength(theirs);
      beaten = other > me;
      tied = tied || other == me;
    }
    if (beaten) continue;
    tied ? ties++ : wins++;
  }
  return (win: wins / samples, tie: ties / samples, counts: counts);
}

List<int> _enumerate(OddsQuery q, List<Card> deck) {
  final counts = List.filled(HandCategory.values.length, 0);
  final cards = [...q.hole, ...q.board];
  void count(List<Card> hand) =>
      counts[_category(HandEvaluator.strength(hand))]++;
  switch (5 - q.board.length) {
    case 0:
      count(cards);
    case 1:
      for (final c in deck) {
        count([...cards, c]);
      }
    default:
      final hand = [...cards, deck[0], deck[1]];
      for (var i = 0; i < deck.length; i++) {
        hand[5] = deck[i];
        for (var j = i + 1; j < deck.length; j++) {
          hand[6] = deck[j];
          count(hand);
        }
      }
  }
  return counts;
}

/// Cartes qui donnent dès la prochaine une meilleure combinaison.
Map<HandCategory, List<Card>> _outs(OddsQuery q, List<Card> deck) {
  final outs = <HandCategory, List<Card>>{};
  if (q.board.length < 3 || q.board.length > 4) return outs;
  final now = _category(HandEvaluator.strength([...q.hole, ...q.board]));
  for (final c in deck) {
    final next = _category(HandEvaluator.strength([...q.hole, ...q.board, c]));
    if (next <= now) continue;
    outs.putIfAbsent(HandCategory.values[next], () => []).add(c);
  }
  return outs;
}

/// Chance écrite en pourcentage.
String oddsPercent(double p) {
  if (p <= 0) return '0 %';
  if (p < 0.01) return '< 1 %';
  if (p > 0.99 && p < 1) return '> 99 %';
  return '${(p * 100).round()} %';
}

/// Chance écrite en fréquence (« 1 sur 6 », « 4 sur 10 »).
String oddsFrequency(double p) {
  if (p <= 0) return 'jamais';
  if (p >= 1) return 'toujours';
  if (p > 0.95) return '> 9 sur 10';
  if (p >= 0.35) return '${(p * 10).round()} sur 10';
  final n = 1 / p;
  return n < 1000 ? '1 sur ${n.round()}' : '1 sur ${(n / 1000).round()} 000';
}
