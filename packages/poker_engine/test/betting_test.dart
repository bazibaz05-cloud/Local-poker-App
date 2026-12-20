import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Vérifie qu'une action est refusée pour la bonne raison, sans rien modifier.
void expectRejected(
  HandEngine hand,
  int seat,
  PlayerAction action,
  RuleViolation violation,
) {
  final toAct = hand.toActSeat;
  final chips = hand.chipsInPlay;
  final pot = hand.potTotal;
  expect(hand.validate(seat, action), violation);
  expect(
    () => hand.act(seat, action),
    throwsA(
      isA<PokerRuleException>().having(
        (e) => e.violation,
        'violation',
        violation,
      ),
    ),
  );
  expect(hand.toActSeat, toAct);
  expect(hand.chipsInPlay, chips);
  expect(hand.potTotal, pot);
}

void main() {
  group('Préflop', () {
    test('blinds, distribution et premier à parler (3 joueurs)', () {
      final events = <GameEvent>[];
      final hand = startHand(stacks: [1000, 1000, 1000], eventsOut: events);
      // Bouton 0, petite blind 1, grosse blind 2 : le bouton parle en premier.
      expect(hand.smallBlindSeat, 1);
      expect(hand.bigBlindSeat, 2);
      expect(hand.toActSeat, 0);
      expect(hand.potTotal, 30);
      final blinds = events.whereType<BlindPosted>().toList();
      expect(blinds.map((b) => (b.seat, b.amount)), [(1, 10), (2, 20)]);
      final dealt = events.whereType<HoleCardsDealt>().single;
      expect(dealt.seatOrder, [1, 2, 0]);
      for (final p in hand.players) {
        expect(p.holeCards.length, 2);
      }

      final legal = hand.legalActionsFor(0)!;
      expect(legal.canCheck, isFalse);
      expect(legal.callAmount, 20);
      expect(legal.canBet, isFalse);
      expect(legal.canRaise, isTrue);
      expect(legal.minRaiseTo, 40);
      expect(legal.maxRaiseTo, 1000);
      expect(legal.potTotal, 30);
      expect(hand.legalActionsFor(1), isNull);
    });

    test('relance minimale = dernière relance complète', () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      hand.act(0, const PlayerAction.raise(60)); // relance de 40
      expect(hand.lastFullRaise, 40);
      expect(hand.legalActionsFor(1)!.minRaiseTo, 100);
      expectRejected(
        hand,
        1,
        const PlayerAction.raise(90),
        RuleViolation.amountTooSmall,
      );
      hand.act(1, const PlayerAction.raise(150)); // relance de 90
      expect(hand.lastFullRaise, 90);
      expect(hand.legalActionsFor(2)!.minRaiseTo, 240);
    });

    test('option de la grosse blind, puis flop', () {
      final events = <GameEvent>[];
      final hand = startHand(stacks: [1000, 1000, 1000]);
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.call());
      // Tout le monde a suivi, mais la grosse blind n'a pas encore parlé.
      expect(hand.toActSeat, 2);
      final legal = hand.legalActionsFor(2)!;
      expect(legal.canCheck, isTrue);
      expect(legal.canRaise, isTrue);
      expect(legal.minRaiseTo, 40);
      events.addAll(hand.act(2, const PlayerAction.check()));
      expect(hand.phase, HandPhase.waitingAdvance);
      expect(events.whereType<BetsCollected>().single.collected, 60);

      events.addAll(hand.advance());
      expect(hand.street, Street.flop);
      expect(hand.board.length, 3);
      // Après le flop, le premier joueur à gauche du bouton parle.
      expect(hand.toActSeat, 1);
    });

    test('la grosse blind peut relancer sur son option', () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.call());
      hand.act(2, const PlayerAction.raise(80));
      expect(hand.toActSeat, 0);
      expect(hand.legalActionsFor(0)!.callAmount, 60);
    });

    test('tout le monde se couche : la grosse blind gagne sans abattage', () {
      final events = <GameEvent>[];
      final hand = startHand(stacks: [1000, 1000, 1000]);
      events.addAll(hand.act(0, const PlayerAction.fold()));
      events.addAll(hand.act(1, const PlayerAction.fold()));
      expect(hand.phase, HandPhase.complete);
      expect(stacksOf(hand), {0: 1000, 1: 990, 2: 1010});
      final returned = events.whereType<UncalledBetReturned>().single;
      expect((returned.seat, returned.amount), (2, 10));
      final award = events.whereType<PotAwarded>().single;
      expect(award.amount, 20);
      expect(award.shares, [const PotShare(2, 20)]);
      expect(award.winningRank, isNull);
      expect(events.whereType<CardsRevealed>(), isEmpty);
      expect(hand.wentToShowdown, isFalse);
      expect(hand.potTotal, 0);
    });
  });

  group('Après le flop', () {
    HandEngine toFlop() {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.call());
      hand.act(2, const PlayerAction.check());
      hand.advance();
      return hand;
    }

    test('mise minimale = une grosse blind', () {
      final hand = toFlop();
      final legal = hand.legalActionsFor(1)!;
      expect(legal.canCheck, isTrue);
      expect(legal.canBet, isTrue);
      expect(legal.canRaise, isFalse);
      expect(legal.minRaiseTo, 20);
      expectRejected(
        hand,
        1,
        const PlayerAction.bet(10),
        RuleViolation.amountTooSmall,
      );
      hand.act(1, const PlayerAction.bet(20));
      expect(hand.currentBet, 20);
    });

    test('miser / relancer : le bon mot est exigé', () {
      final hand = toFlop();
      expectRejected(
        hand,
        1,
        const PlayerAction.raise(40),
        RuleViolation.useBet,
      );
      expectRejected(
        hand,
        1,
        const PlayerAction.call(),
        RuleViolation.nothingToCall,
      );
      hand.act(1, const PlayerAction.bet(50));
      expectRejected(
        hand,
        2,
        const PlayerAction.bet(100),
        RuleViolation.useRaise,
      );
      expectRejected(
        hand,
        2,
        const PlayerAction.check(),
        RuleViolation.cannotCheck,
      );
      expectRejected(
        hand,
        2,
        const PlayerAction.raise(2000),
        RuleViolation.amountTooLarge,
      );
      expectRejected(
        hand,
        2,
        const PlayerAction.of(ActionKind.raise),
        RuleViolation.amountMissing,
      );
    });

    test('tour de paroles complet, jusqu’à l’abattage', () {
      final hand = toFlop();
      for (var street = 0; street < 3; street++) {
        hand.act(1, const PlayerAction.check());
        hand.act(2, const PlayerAction.check());
        hand.act(0, const PlayerAction.check());
        expect(hand.phase, HandPhase.waitingAdvance);
        hand.advance();
      }
      expect(hand.phase, HandPhase.complete);
      expect(hand.wentToShowdown, isTrue);
      expect(hand.chipsInPlay, 3000);
    });

    test('se coucher alors que parole est possible : autorisé', () {
      final hand = toFlop();
      expect(hand.validate(1, const PlayerAction.fold()), isNull);
      hand.act(1, const PlayerAction.fold());
      expect(hand.player(1)!.hasFolded, isTrue);
    });
  });

  group('All-in et réouverture des enchères', () {
    test('all-in incomplet : ne rouvre pas les enchères', () {
      final hand = startHand(stacks: [1000, 150, 1000]);
      hand.act(0, const PlayerAction.raise(100)); // relance complète de 80
      final events = hand.act(
        1,
        const PlayerAction.allIn(),
      ); // à 150 : +50 < 80
      final acted = events.whereType<PlayerActed>().single;
      expect(acted.kind, ActionKind.raise);
      expect(acted.isAllIn, isTrue);
      expect(hand.currentBet, 150);
      expect(hand.lastFullRaise, 80);
      // La grosse blind n'a pas encore parlé : elle peut relancer (à 230 au moins).
      final bb = hand.legalActionsFor(2)!;
      expect(bb.canRaise, isTrue);
      expect(bb.minRaiseTo, 230);
      hand.act(2, const PlayerAction.call());
      // Le relanceur initial ne fait face qu'à +50 : suivre ou se coucher.
      final legal = hand.legalActionsFor(0)!;
      expect(legal.callAmount, 50);
      expect(legal.canRaise, isFalse);
      expect(legal.canAllIn, isFalse);
      expectRejected(
        hand,
        0,
        const PlayerAction.raise(400),
        RuleViolation.raiseNotAllowed,
      );
      expectRejected(
        hand,
        0,
        const PlayerAction.allIn(),
        RuleViolation.raiseNotAllowed,
      );
      hand.act(0, const PlayerAction.call());
      expect(hand.phase, HandPhase.waitingAdvance);
      // Deux joueurs peuvent encore miser : pas de cartes montrées.
      expect(hand.isRevealed, isFalse);
    });

    test(
      'all-ins courts cumulés atteignant une relance complète : rouvert',
      () {
        // Sièges : 0 bouton (150), 1 PB (210), 2 GB, 3 premier à parler.
        final hand = startHand(stacks: [150, 210, 1000, 1000]);
        expect(hand.toActSeat, 3);
        hand.act(3, const PlayerAction.raise(100)); // relance complète de 80
        hand.act(0, const PlayerAction.allIn()); // 150 : +50
        hand.act(1, const PlayerAction.allIn()); // 210 : +60 (cumul +110)
        hand.act(
          2,
          const PlayerAction.call(),
        ); // la grosse blind a encore des jetons
        final legal = hand.legalActionsFor(3)!;
        expect(legal.callAmount, 110);
        expect(legal.canRaise, isTrue);
        expect(legal.minRaiseTo, 290);
      },
    );

    test('si les autres sont all-in ou couchés, on ne peut que suivre', () {
      final hand = startHand(stacks: [150, 210, 1000, 1000]);
      hand.act(3, const PlayerAction.raise(100));
      hand.act(0, const PlayerAction.allIn());
      hand.act(1, const PlayerAction.allIn());
      hand.act(2, const PlayerAction.fold());
      final legal = hand.legalActionsFor(3)!;
      expect(legal.canRaise, isFalse);
      expect(legal.callAmount, 110);
    });

    test('suivre all-in pour moins', () {
      final hand = startHand(stacks: [1000, 1000, 50]);
      hand.act(0, const PlayerAction.raise(200));
      hand.act(1, const PlayerAction.fold());
      final legal = hand.legalActionsFor(2)!;
      expect(legal.callAmount, 30);
      expect(legal.callIsAllIn, isTrue);
      expect(legal.canRaise, isFalse);
      expect(legal.canAllIn, isTrue);
      final events = hand.act(2, const PlayerAction.call());
      // La part non suivie de la relance est rendue : 200 - 50 = 150.
      final returned = events.whereType<UncalledBetReturned>().single;
      expect((returned.seat, returned.amount), (0, 150));
      expect(hand.potTotal, 110);
      // Plus qu'un joueur capable de miser : les mains sont montrées.
      expect(hand.isRevealed, isTrue);
      expect(events.whereType<CardsRevealed>().single.hands.length, 2);
      advanceAll(hand);
      expect(hand.phase, HandPhase.complete);
      expect(hand.board.length, 5);
    });

    test('plus aucun adversaire ne peut répondre : pas de relance', () {
      final hand = startHand(stacks: [1000, 1000, 300]);
      hand.act(0, const PlayerAction.fold());
      hand.act(1, const PlayerAction.raise(600));
      // La grosse blind (300) ne peut que suivre (tapis) ou se coucher.
      final bb = hand.legalActionsFor(2)!;
      expect(bb.canRaise, isFalse);
      expect(bb.callIsAllIn, isTrue);
      hand.act(2, const PlayerAction.allIn());
      expect(hand.phase, HandPhase.waitingAdvance);
    });
  });

  group('Grosse blind trop courte', () {
    test('tête-à-tête : la petite blind doit compléter à la blind entière', () {
      final hand = startHand(stacks: [1000, 15]);
      // Tête-à-tête : le bouton (0) paie la petite blind.
      expect(hand.smallBlindSeat, 0);
      expect(hand.player(1)!.isAllIn, isTrue);
      expect(hand.currentBet, 20);
      expect(hand.toActSeat, 0);
      final legal = hand.legalActionsFor(0)!;
      expect(legal.callAmount, 10);
      expect(legal.canRaise, isFalse);
      final events = hand.act(0, const PlayerAction.call());
      final returned = events.whereType<UncalledBetReturned>().single;
      expect((returned.seat, returned.amount), (0, 5));
      expect(hand.potTotal, 30);
      expect(hand.isRevealed, isTrue);
    });

    test('tête-à-tête : la petite blind couvre déjà la grosse blind', () {
      final events = <GameEvent>[];
      final hand = startHand(stacks: [1000, 8], eventsOut: events);
      // Personne n'a besoin d'agir : le tour se ferme tout de suite.
      expect(hand.phase, HandPhase.waitingAdvance);
      final returned = events.whereType<UncalledBetReturned>().single;
      expect((returned.seat, returned.amount), (0, 2));
      expect(hand.potTotal, 16);
      advanceAll(hand);
      expect(hand.phase, HandPhase.complete);
      expect(hand.chipsInPlay, 1008);
    });

    test('à plusieurs : il faut suivre la grosse blind complète', () {
      final hand = startHand(stacks: [1000, 1000, 15]);
      expect(hand.legalActionsFor(0)!.callAmount, 20);
      expect(hand.legalActionsFor(0)!.minRaiseTo, 40);
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.call());
      expect(hand.phase, HandPhase.waitingAdvance);
      // Pot principal 45 (15 × 3), pot secondaire 10 entre les deux autres.
      expect(hand.collectedPots, [
        const Pot(amount: 45, eligibleSeats: [0, 1, 2]),
        const Pot(amount: 10, eligibleSeats: [0, 1]),
      ]);
      hand.advance();
      // Deux joueurs peuvent encore miser : un tour d'enchères a lieu.
      expect(hand.phase, HandPhase.betting);
      expect(hand.toActSeat, 1);
    });
  });

  group('Tête-à-tête', () {
    test('le bouton parle en premier préflop, en dernier ensuite', () {
      final hand = startHand(stacks: [1000, 1000]);
      expect(hand.buttonSeat, 0);
      expect(hand.smallBlindSeat, 0);
      expect(hand.bigBlindSeat, 1);
      expect(hand.toActSeat, 0);
      hand.act(0, const PlayerAction.call());
      expect(hand.toActSeat, 1);
      hand.act(1, const PlayerAction.check());
      hand.advance();
      expect(hand.toActSeat, 1);
    });
  });

  group('Validation', () {
    test('pas son tour, siège inconnu, main terminée', () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      expectRejected(
        hand,
        1,
        const PlayerAction.fold(),
        RuleViolation.notYourTurn,
      );
      expectRejected(
        hand,
        7,
        const PlayerAction.fold(),
        RuleViolation.unknownSeat,
      );
      hand.act(0, const PlayerAction.fold());
      hand.act(1, const PlayerAction.fold());
      expect(
        hand.validate(2, const PlayerAction.check()),
        RuleViolation.handNotBetting,
      );
      expect(() => hand.advance(), throwsStateError);
    });

    test("montant multiple de l'unité de jeton", () {
      final hand = startHand(
        stacks: [1000, 1000, 1000],
        blinds: const BlindLevel(5, 10),
        chipUnit: 5,
      );
      expectRejected(
        hand,
        0,
        const PlayerAction.raise(27),
        RuleViolation.amountNotMultipleOfUnit,
      );
      hand.act(0, const PlayerAction.raise(25));
      expect(hand.currentBet, 25);
    });

    test('le tapis est accepté même sous la relance minimale', () {
      final hand = startHand(stacks: [30, 1000, 1000]);
      final legal = hand.legalActionsFor(0)!;
      expect(legal.minRaiseTo, 30); // borné au tapis
      expect(legal.maxRaiseTo, 30);
      hand.act(0, const PlayerAction.raise(30));
      expect(hand.player(0)!.isAllIn, isTrue);
    });

    test('démarrer deux fois ou avancer sans attente : erreur', () {
      final hand = startHand(stacks: [1000, 1000]);
      expect(hand.start, throwsStateError);
      expect(hand.advance, throwsStateError);
    });
  });
}
