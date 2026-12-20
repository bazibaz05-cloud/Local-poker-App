import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

/// Action légale tirée au hasard, avec des montants variés.
PlayerAction randomLegalAction(LegalActions legal, Random rng) {
  final options = <PlayerAction>[const PlayerAction.fold()];
  if (legal.canCheck) {
    options.addAll(const [PlayerAction.check(), PlayerAction.check()]);
  }
  if (legal.callAmount > 0) {
    options.addAll(const [PlayerAction.call(), PlayerAction.call()]);
  }
  if (legal.canBetOrRaise) {
    final unit = legal.chipUnit;
    final low = legal.minRaiseTo;
    final high = legal.maxRaiseTo;
    final int amount;
    switch (rng.nextInt(4)) {
      case 0:
        amount = low;
      case 1:
        amount = high;
      default:
        amount = low + rng.nextInt((high - low) ~/ unit + 1) * unit;
    }
    options.add(
      legal.canBet ? PlayerAction.bet(amount) : PlayerAction.raise(amount),
    );
  }
  if (legal.canAllIn && rng.nextInt(4) == 0) {
    options.add(const PlayerAction.allIn());
  }
  return options[rng.nextInt(options.length)];
}

/// Action quelconque (souvent invalide) pour vérifier les refus.
PlayerAction randomAnyAction(Random rng) {
  final kind = ActionKind.values[rng.nextInt(ActionKind.values.length)];
  final amount = rng.nextBool() ? rng.nextInt(5000) - 100 : null;
  return PlayerAction.of(kind, amount);
}

/// Statistiques de la campagne de tests.
class Stats {
  int games = 0;
  int hands = 0;
  int actions = 0;
  int rejected = 0;
  int showdowns = 0;
  int sidePots = 0;
  int splitPots = 0;
  int timeouts = 0;
}

void checkInvariants(Game game) {
  expect(game.chipsCounted, game.totalChips, reason: 'jetons non conservés');
  final hand = game.hand;
  if (hand == null) return;
  for (final p in hand.players) {
    expect(p.stack, greaterThanOrEqualTo(0));
    expect(p.committedStreet, greaterThanOrEqualTo(0));
    expect(p.committedTotal, greaterThanOrEqualTo(p.committedStreet));
    if (hand.phase == HandPhase.betting) {
      expect(p.committedStreet, lessThanOrEqualTo(hand.currentBet));
    }
  }
  if (hand.phase == HandPhase.betting) {
    final toAct = hand.toActSeat!;
    expect(hand.legalActionsFor(toAct), isNotNull);
    for (final p in hand.players) {
      if (p.seat != toAct) expect(hand.legalActionsFor(p.seat), isNull);
    }
    final actor = hand.player(toAct)!;
    expect(actor.hasFolded, isFalse);
    expect(actor.stack, greaterThan(0));
  }
}

/// Joue une partie complète et renvoie la suite des événements.
List<GameEvent> playGame(int seed, Stats stats) {
  final rng = Random(seed);
  final playerCount = 2 + rng.nextInt(7);
  final unit = rng.nextBool() ? 1 : 5;
  final chipSet = unit == 1
      ? ChipSet.standard
      : ChipSet(const [
          ChipDenomination(value: 5, color: 0xFFD32F2F, nameFr: 'rouge'),
          ChipDenomination(value: 25, color: 0xFF2E7D32, nameFr: 'vert'),
          ChipDenomination(value: 100, color: 0xFF212121, nameFr: 'noir'),
        ]);
  final config = TableConfig(chipSet: chipSet, startingStack: 1000);
  final game = Game(
    config: config,
    seats: [
      for (var i = 0; i < playerCount; i++)
        SeatedPlayer(id: 'j$i', stack: (1 + rng.nextInt(60)) * 25 * unit),
    ],
    firstButtonSeat: rng.nextInt(playerCount),
    random: Random(seed * 31 + 7),
  );
  final all = <GameEvent>[];
  stats.games++;
  while (!game.isOver) {
    if (game.handNumber % 8 == 7) game.scheduleNextLevel();
    final handEvents = <GameEvent>[...game.startHand()];
    stats.hands++;
    final hand = game.hand!;
    final hole = {for (final p in hand.players) ...p.holeCards};
    expect(hole.length, hand.players.length * 2);
    var steps = 0;
    while (game.isHandInProgress) {
      checkInvariants(game);
      expect(++steps, lessThan(1000), reason: 'main sans fin');
      if (hand.phase == HandPhase.waitingAdvance) {
        handEvents.addAll(game.advance());
        continue;
      }
      final seat = hand.toActSeat!;
      // De temps en temps, une action quelconque : refusée sans effet ou jouée.
      if (rng.nextInt(5) == 0) {
        final wrongSeat = rng.nextInt(game.seatCount);
        final attempt = randomAnyAction(rng);
        final violation = game.validate(wrongSeat, attempt);
        if (violation != null) {
          final chips = game.chipsCounted;
          final pot = hand.potTotal;
          expect(
            () => game.act(wrongSeat, attempt),
            throwsA(isA<PokerRuleException>()),
          );
          expect(hand.toActSeat, seat);
          expect(hand.potTotal, pot);
          expect(game.chipsCounted, chips);
          stats.rejected++;
          continue;
        }
        handEvents.addAll(game.act(wrongSeat, attempt));
        stats.actions++;
        continue;
      }
      if (rng.nextInt(10) == 0) {
        handEvents.addAll(game.timeout(seat));
        stats.timeouts++;
      } else {
        final legal = game.legalActionsFor(seat)!;
        final action = randomLegalAction(legal, rng);
        expect(
          game.validate(seat, action),
          isNull,
          reason: 'action légale refusée : $action',
        );
        handEvents.addAll(game.act(seat, action));
      }
      stats.actions++;
    }
    checkInvariants(game);

    // Le tableau ne contient aucune carte privée, et aucune carte d'un joueur
    // couché n'est montrée.
    final board = hand.board.toSet();
    expect(board.length, hand.board.length);
    expect(board.intersection(hole), isEmpty);
    for (final e in handEvents.whereType<CardsRevealed>()) {
      for (final h in e.hands) {
        expect(hand.player(h.seat)!.hasFolded, isFalse);
      }
    }
    // Tout ce qui a été misé a été redistribué.
    final awarded = handEvents.whereType<PotAwarded>().fold(
      0,
      (sum, e) => sum + e.amount,
    );
    final committed = hand.players.fold(0, (sum, p) => sum + p.committedTotal);
    expect(awarded, committed);
    for (final e in handEvents.whereType<PotAwarded>()) {
      expect(e.shares.fold(0, (s, sh) => s + sh.amount), e.amount);
      for (final share in e.shares) {
        expect(share.amount % unit, 0);
      }
      if (e.potIndex > 0) stats.sidePots++;
      if (e.shares.length > 1) stats.splitPots++;
    }
    if (hand.wentToShowdown) stats.showdowns++;
    all.addAll(handEvents);
  }
  // Fin de partie : un seul joueur a tous les jetons.
  final winners = game.players.where((p) => !p.isEliminated).toList();
  expect(winners.length, 1);
  expect(winners.single.stack, game.totalChips);
  expect(winners.single.finishPlace, 1);
  final places = game.players.map((p) => p.finishPlace).toList();
  expect(
    places.every((p) => p != null && p >= 1 && p <= game.seatCount),
    isTrue,
  );
  return all;
}

void main() {
  test('au moins 10 000 mains aléatoires : invariants respectés', () {
    final stats = Stats();
    var seed = 1;
    while (stats.hands < 10000) {
      playGame(seed++, stats);
    }
    // Les situations intéressantes doivent avoir été rencontrées.
    expect(stats.showdowns, greaterThan(1000));
    expect(stats.sidePots, greaterThan(200));
    expect(stats.splitPots, greaterThan(50));
    expect(stats.rejected, greaterThan(1000));
    expect(stats.timeouts, greaterThan(1000));
    // ignore: avoid_print
    print(
      'Fuzz : ${stats.games} parties, ${stats.hands} mains, '
      '${stats.actions} actions, ${stats.rejected} actions refusées, '
      '${stats.showdowns} abattages, ${stats.sidePots} pots secondaires, '
      '${stats.splitPots} pots partagés, ${stats.timeouts} temps écoulés.',
    );
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('déterminisme : même graine, même partie', () {
    String summary(List<GameEvent> events) => events
        .map(
          (e) => switch (e) {
            PlayerActed(:final seat, :final kind, :final amountAdded) =>
              'A$seat${kind.name}$amountAdded',
            PotAwarded(:final shares) => 'P${shares.join()}',
            BoardDealt(:final cards) => 'B${cards.join()}',
            _ => e.runtimeType.toString(),
          },
        )
        .join('|');
    expect(
      summary(playGame(424242, Stats())),
      summary(playGame(424242, Stats())),
    );
  });
}
