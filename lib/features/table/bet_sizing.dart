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
