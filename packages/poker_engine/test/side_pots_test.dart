import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

PotContribution live(int seat, int amount) =>
    PotContribution(seat: seat, amount: amount, folded: false);

PotContribution folded(int seat, int amount) =>
    PotContribution(seat: seat, amount: amount, folded: true);

void main() {
  group('Calcul des pots', () {
    test('mises égales : un seul pot', () {
      expect(
        PotCalculator.computePots([live(0, 100), live(1, 100), live(2, 100)]),
        [
          const Pot(amount: 300, eligibleSeats: [0, 1, 2]),
        ],
      );
    });

    test('trois all-ins de tailles différentes : trois pots', () {
      final pots = PotCalculator.computePots([
        live(0, 100),
        live(1, 250),
        live(2, 600),
        live(3, 600),
      ]);
      expect(pots, [
        const Pot(amount: 400, eligibleSeats: [0, 1, 2, 3]),
        const Pot(amount: 450, eligibleSeats: [1, 2, 3]),
        const Pot(amount: 700, eligibleSeats: [2, 3]),
      ]);
    });

    test("l'argent des joueurs couchés reste dans les pots", () {
      final pots = PotCalculator.computePots([
        live(3, 50),
        live(0, 200),
        live(1, 200),
        folded(2, 20),
      ]);
      expect(pots, [
        const Pot(amount: 170, eligibleSeats: [0, 1, 3]),
        const Pot(amount: 300, eligibleSeats: [0, 1]),
      ]);
    });

    test('argent mort au-dessus du dernier palier : ajouté au dernier pot', () {
      expect(PotCalculator.computePots([live(0, 100), folded(1, 300)]), [
        const Pot(amount: 400, eligibleSeats: [0]),
      ]);
    });

    test(
      'contributions nulles ignorées, tout couché : pot sans ayant droit',
      () {
        expect(PotCalculator.computePots([live(0, 0), folded(1, 0)]), isEmpty);
        expect(PotCalculator.computePots([folded(0, 30), folded(1, 20)]), [
          const Pot(amount: 50, eligibleSeats: []),
        ]);
      },
    );

    test('la somme des pots égale la somme des contributions', () {
      final contributions = [
        live(0, 37),
        folded(1, 500),
        live(2, 1200),
        live(3, 37),
        live(4, 640),
        folded(5, 5),
      ];
      final pots = PotCalculator.computePots(contributions);
      expect(
        pots.fold(0, (s, p) => s + p.amount),
        contributions.fold(0, (s, c) => s + c.amount),
      );
    });
  });

  group('Partage et jetons indivisibles', () {
    test('partage égal', () {
      expect(
        PotCalculator.split(amount: 100, winnersInOrder: [3, 1], unit: 1),
        [const PotShare(3, 50), const PotShare(1, 50)],
      );
    });

    test('jeton indivisible au premier gagnant à gauche du bouton', () {
      expect(PotCalculator.split(amount: 25, winnersInOrder: [2, 0], unit: 1), [
        const PotShare(2, 13),
        const PotShare(0, 12),
      ]);
      expect(
        PotCalculator.split(amount: 100, winnersInOrder: [4, 5, 1], unit: 1),
        [const PotShare(4, 34), const PotShare(5, 33), const PotShare(1, 33)],
      );
    });

    test('en unités de jeton (plus petit jeton = 5)', () {
      expect(PotCalculator.split(amount: 25, winnersInOrder: [2, 0], unit: 5), [
        const PotShare(2, 15),
        const PotShare(0, 10),
      ]);
      expect(
        PotCalculator.split(amount: 35, winnersInOrder: [0, 1, 2], unit: 5),
        [const PotShare(0, 15), const PotShare(1, 10), const PotShare(2, 10)],
      );
    });

    test('aucun gagnant : erreur', () {
      expect(
        () => PotCalculator.split(amount: 10, winnersInOrder: [], unit: 1),
        throwsArgumentError,
      );
    });
  });

  group('Mains complètes avec pots secondaires', () {
    test('trois tapis : chacun gagne le pot auquel il a droit', () {
      // 0 (100) As As, 1 (300) Rois, 2 (500) Dames. Bouton 0, PB 1, GB 2.
      final events = <GameEvent>[];
      final hand = startHand(
        stacks: [100, 300, 500],
        hole: {0: 'As Ah', 1: 'Ks Kh', 2: 'Qs Qh'},
        board: '2c 7d 9h 3s 4c',
      );
      hand.act(0, const PlayerAction.allIn());
      hand.act(1, const PlayerAction.allIn());
      events.addAll(hand.act(2, const PlayerAction.call()));
      expect(hand.isRevealed, isTrue);
      expect(events.whereType<BetsCollected>().single.pots, [
        const Pot(amount: 300, eligibleSeats: [0, 1, 2]),
        const Pot(amount: 400, eligibleSeats: [1, 2]),
      ]);
      events.addAll(advanceAll(hand));
      expect(stacksOf(hand), {0: 300, 1: 400, 2: 200});
      final awards = events.whereType<PotAwarded>().toList();
      // Le pot secondaire est attribué avant le pot principal.
      expect(awards.map((a) => a.potIndex), [1, 0]);
      expect(awards[0].shares, [const PotShare(1, 400)]);
      expect(awards[1].shares, [const PotShare(0, 300)]);
      expect(awards[1].winningRank!.labelFr, "Paire d'As");
    });

    test('argent mort et pot secondaire partagé', () {
      // 0 bouton (1000), 1 PB (1000), 2 GB (1000), 3 premier à parler (50).
      final hand = startHand(
        stacks: [1000, 1000, 1000, 50],
        hole: {3: 'As Ad', 0: 'Kc Qd', 1: 'Kd Qc', 2: '8c 6d'},
        board: 'Ah 7s 2h 9c 4d',
      );
      hand.act(3, const PlayerAction.allIn());
      hand.act(0, const PlayerAction.raise(200));
      hand.act(1, const PlayerAction.call());
      hand.act(2, const PlayerAction.fold()); // 20 d'argent mort
      expect(hand.collectedPots, [
        const Pot(amount: 170, eligibleSeats: [0, 1, 3]),
        const Pot(amount: 300, eligibleSeats: [0, 1]),
      ]);
      hand.advance(); // flop
      expect(hand.toActSeat, 1);
      hand.act(1, const PlayerAction.check());
      hand.act(0, const PlayerAction.bet(100));
      hand.act(1, const PlayerAction.call());
      hand.advance(); // turn
      hand.act(1, const PlayerAction.check());
      hand.act(0, const PlayerAction.check());
      hand.advance(); // river
      hand.act(1, const PlayerAction.check());
      hand.act(0, const PlayerAction.check());
      final events = hand.advance(); // abattage
      // Brelan d'As : pot principal. Égalité K-Q : pot secondaire partagé.
      expect(stacksOf(hand), {0: 950, 1: 950, 2: 980, 3: 170});
      final showdown = events.whereType<ShowdownEvaluated>().single;
      expect(showdown.results.map((r) => r.seat), [1, 3, 0]);
      expect(hand.chipsInPlay, 3050);
    });

    test('égalité dans le pot principal seulement', () {
      final hand = startHand(
        stacks: [100, 1000, 1000],
        hole: {0: 'Ac Kd', 1: 'Ah Kc', 2: '5h 4c'},
        board: '2s 7d 9c Js 3h',
      );
      hand.act(0, const PlayerAction.allIn());
      hand.act(1, const PlayerAction.raise(300));
      hand.act(2, const PlayerAction.call());
      while (hand.phase != HandPhase.complete) {
        if (hand.phase == HandPhase.waitingAdvance) {
          hand.advance();
        } else {
          hand.act(hand.toActSeat!, const PlayerAction.check());
        }
      }
      // Pot principal 300 partagé (150 + 150), pot secondaire 400 au siège 1.
      expect(stacksOf(hand), {0: 150, 1: 1250, 2: 700});
    });

    test('jeton indivisible : au premier gagnant à gauche du bouton', () {
      final hand = startHand(
        stacks: [1000, 1000, 1000],
        blinds: const BlindLevel(5, 10),
        chipUnit: 5,
        hole: {0: '2c 3d', 2: '4h 5c'},
        board: 'As Ks Qs Js Ts',
      );
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.fold()); // 5 d'argent mort : pot de 25
      hand.act(2, const PlayerAction.check());
      while (hand.phase != HandPhase.complete) {
        if (hand.phase == HandPhase.waitingAdvance) {
          hand.advance();
        } else {
          hand.act(hand.toActSeat!, const PlayerAction.check());
        }
      }
      // Quinte flush royale sur le tableau : partage. 25 = 5 unités de 5 :
      // le siège 2 (premier gagnant à gauche du bouton 0) prend l'unité en plus.
      expect(stacksOf(hand), {0: 1000, 1: 995, 2: 1005});
    });

    test('mise non suivie rendue quand les autres sont all-in pour moins', () {
      final events = <GameEvent>[];
      final hand = startHand(stacks: [1000, 1000, 100]);
      hand.act(0, const PlayerAction.raise(500));
      hand.act(1, const PlayerAction.fold());
      events.addAll(hand.act(2, const PlayerAction.allIn()));
      final returned = events.whereType<UncalledBetReturned>().single;
      expect((returned.seat, returned.amount), (0, 400));
      expect(hand.collectedPots, [
        const Pot(amount: 210, eligibleSeats: [0, 2]),
      ]);
    });
  });
}
