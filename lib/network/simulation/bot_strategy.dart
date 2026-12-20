import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../protocol/game_payloads.dart';

/// Manière de jouer d'un bot. Elle ne voit que ce que voit un joueur :
/// les actions légales envoyées par l'hôte.
abstract base class BotStrategy {
  /// Crée la stratégie.
  const BotStrategy();

  /// Nom affiché dans le rapport.
  String get name;

  /// Choisit une action légale.
  PlayerAction choose(ActionOptions options, Random random);

  /// Stratégies disponibles, par nom.
  static final Map<String, BotStrategy Function()> all = {
    'aleatoire': RandomStrategy.new,
    'prudent': CautiousStrategy.new,
    'agressif': AggressiveStrategy.new,
    'tapis': AllInStrategy.new,
  };

  /// Montant « à » tiré entre le minimum et [cap] (borné au maximum),
  /// multiple de l'unité.
  static int raiseAmount(ActionOptions o, Random random, {int? cap}) {
    final unit = o.chipUnit;
    final low = o.minRaiseTo;
    final high = min(o.maxRaiseTo, max(low, cap ?? o.maxRaiseTo));
    if (high <= low) return low;
    final steps = (high - low) ~/ unit;
    return low + random.nextInt(steps + 1) * unit;
  }

  /// Mise ou relance de [to] selon la situation.
  static PlayerAction betOrRaise(ActionOptions o, int to) {
    if (to >= o.allInTo && o.canAllIn) return const PlayerAction.allIn();
    return o.canBet ? PlayerAction.bet(to) : PlayerAction.raise(to);
  }

  /// Parole si possible, sinon suivre.
  static PlayerAction checkOrCall(ActionOptions o) =>
      o.canCheck ? const PlayerAction.check() : const PlayerAction.call();
}

/// Joue n'importe quelle action légale, montants compris.
final class RandomStrategy extends BotStrategy {
  /// Crée la stratégie.
  const RandomStrategy();

  @override
  String get name => 'aléatoire';

  @override
  PlayerAction choose(ActionOptions o, Random random) {
    final roll = random.nextDouble();
    if (roll < 0.12) return const PlayerAction.fold();
    if (roll < 0.62 || !o.canBetOrRaise) {
      return o.canAllIn && roll > 0.97
          ? const PlayerAction.allIn()
          : BotStrategy.checkOrCall(o);
    }
    if (roll < 0.92) {
      return BotStrategy.betOrRaise(o, BotStrategy.raiseAmount(o, random));
    }
    return o.canAllIn ? const PlayerAction.allIn() : BotStrategy.checkOrCall(o);
  }
}

/// Parle et suit les petites mises, se couche face aux grosses.
final class CautiousStrategy extends BotStrategy {
  /// Crée la stratégie.
  const CautiousStrategy();

  @override
  String get name => 'prudent';

  @override
  PlayerAction choose(ActionOptions o, Random random) {
    if (o.canCheck) {
      if (o.canBet && random.nextDouble() < 0.1) {
        return PlayerAction.bet(o.minRaiseTo);
      }
      return const PlayerAction.check();
    }
    final cheap = o.callAmount * 6 <= o.stack + o.committed;
    if (cheap || random.nextDouble() < 0.25) return const PlayerAction.call();
    return const PlayerAction.fold();
  }
}

/// Mise et relance souvent, jusqu'à trois fois le pot.
final class AggressiveStrategy extends BotStrategy {
  /// Crée la stratégie.
  const AggressiveStrategy();

  @override
  String get name => 'agressif';

  @override
  PlayerAction choose(ActionOptions o, Random random) {
    final roll = random.nextDouble();
    if (o.canBetOrRaise && roll < 0.5) {
      final cap = o.currentBet + 3 * max<int>(o.potTotal, o.minRaiseTo);
      return BotStrategy.betOrRaise(
        o,
        BotStrategy.raiseAmount(o, random, cap: cap),
      );
    }
    if (roll < 0.92) return BotStrategy.checkOrCall(o);
    return o.canCheck ? const PlayerAction.check() : const PlayerAction.fold();
  }
}

/// Fait tapis très souvent, pour multiplier les pots secondaires.
final class AllInStrategy extends BotStrategy {
  /// Crée la stratégie.
  const AllInStrategy();

  @override
  String get name => 'tapis';

  @override
  PlayerAction choose(ActionOptions o, Random random) {
    final roll = random.nextDouble();
    if (o.canAllIn && roll < 0.35) return const PlayerAction.allIn();
    if (roll < 0.9) return BotStrategy.checkOrCall(o);
    return o.canCheck ? const PlayerAction.check() : const PlayerAction.fold();
  }
}

/// Raccourci : vrai si une mise ou une relance est possible.
extension on ActionOptions {
  bool get canBetOrRaise => canBet || canRaise;
}
