import 'dart:math' as math;

import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';

/// Raccourcis de mise proposés au-dessus du curseur.
enum BetPreset {
  /// Moitié du pot.
  half(0.5),

  /// Trois quarts du pot.
  threeQuarters(0.75),

  /// Taille du pot.
  pot(1),

  /// Tapis.
  allIn(null);

  const BetPreset(this.fraction);

  /// Fraction du pot (`null` pour le tapis).
  final double? fraction;
}

/// Calcul des montants de mise et de relance (fonctions pures, testées).
///
/// Tous les montants sont des montants « à » : total misé sur le tour.
final class BetSizing {
  /// Crée le calcul pour les options [options].
  const BetSizing(this.options);

  /// Options reçues avec la demande d'action.
  final ActionOptions options;

  /// Vrai si une mise ou une relance d'un montant choisi est possible.
  bool get canSize => options.canBet || options.canRaise;

  /// Montant minimal.
  int get min => options.minRaiseTo;

  /// Montant maximal (tapis).
  int get max => options.maxRaiseTo;

  /// Ramène [amount] dans les limites, au multiple de l'unité le plus
  /// proche ; le tapis reste toujours atteignable même s'il n'est pas un
  /// multiple de l'unité.
  int clamp(num amount) {
    if (amount >= max) return max;
    if (amount <= min) return min;
    final unit = options.chipUnit <= 0 ? 1 : options.chipUnit;
    final snapped = (amount / unit).round() * unit;
    if (snapped >= max) return max;
    if (snapped <= min) return min;
    return snapped;
  }

  /// Montant à la position [t] (0 à 1) du curseur, sur une échelle
  /// logarithmique : autant de course pour doubler une petite mise qu'une
  /// grosse. Le montant est arrondi à un chiffre rond, d'au plus 1/40 de sa
  /// valeur, sans descendre sous l'unité de jeton.
  int amountAt(double t) {
    if (t <= 0 || max <= min) return min;
    if (t >= 1) return max;
    final low = math.max(1, min);
    final raw = low * math.pow(max / low, t);
    final unit = math.max(1, options.chipUnit);
    var round = unit;
    for (var n = 0; ; n++) {
      final next = unit * const [1, 2, 5][n % 3] * math.pow(10, n ~/ 3).toInt();
      if (next > raw / 40) break;
      round = next;
    }
    return clamp((raw / round).round() * round);
  }

  /// Position (0 à 1) du montant [amount] sur le curseur, réciproque de
  /// [amountAt].
  double positionOf(int amount) {
    final low = math.max(1, min);
    if (max <= low || amount <= low) return 0;
    if (amount >= max) return 1;
    return math.log(amount / low) / math.log(max / low);
  }

  /// Montant d'un raccourci : avec B la mise à suivre, P le pot (mises du
  /// tour comprises) et c ma mise déjà engagée sur le tour, une relance de
  /// la fraction f du pot va à B + f·(P + B − c) (le pot après avoir suivi).
  int preset(BetPreset preset) {
    final f = preset.fraction;
    if (f == null) return max;
    final b = options.currentBet;
    final p = options.potTotal;
    final c = options.committed;
    return clamp(b + f * (p + b - c));
  }

  /// Pas des boutons − et + : une grosse blind, à défaut l'unité.
  int step(int bigBlind) =>
      bigBlind > 0 ? bigBlind : (options.chipUnit <= 0 ? 1 : options.chipUnit);

  /// Action à envoyer pour le montant [to].
  PlayerAction actionFor(int to) {
    final amount = clamp(to);
    if (amount >= options.allInTo && options.canAllIn) {
      return const PlayerAction.allIn();
    }
    return options.canBet
        ? PlayerAction.bet(amount)
        : PlayerAction.raise(amount);
  }
}
