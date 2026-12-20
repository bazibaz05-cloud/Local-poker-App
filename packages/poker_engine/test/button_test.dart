import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

BlindPositions pos(int button, int sbPos, int? sb, int bb) => BlindPositions(
  button: button,
  smallBlindPosition: sbPos,
  smallBlind: sb,
  bigBlind: bb,
);

void main() {
  group('Première main', () {
    test('3 joueurs ou plus : PB et GB à gauche du bouton', () {
      expect(
        PositionRules.firstHand(button: 0, active: [true, true, true, true]),
        pos(0, 1, 1, 2),
      );
      expect(
        PositionRules.firstHand(button: 3, active: [true, true, true, true]),
        pos(3, 0, 0, 1),
      );
    });

    test('tête-à-tête : le bouton paie la petite blind', () {
      expect(
        PositionRules.firstHand(button: 1, active: [true, true]),
        pos(1, 1, 1, 0),
      );
    });

    test('bouton sur un joueur inactif ou moins de deux joueurs : erreur', () {
      expect(
        () => PositionRules.firstHand(button: 0, active: [false, true, true]),
        throwsArgumentError,
      );
      expect(
        () => PositionRules.firstHand(button: 0, active: [true, false]),
        throwsStateError,
      );
    });
  });

  group('Rotation normale', () {
    test('le bouton et les blinds avancent d’un siège à chaque main', () {
      final active = [true, true, true, true];
      var p = PositionRules.firstHand(button: 0, active: active);
      final seen = <(int, int?, int)>[];
      for (var i = 0; i < 5; i++) {
        seen.add((p.button, p.smallBlind, p.bigBlind));
        p = PositionRules.nextHand(previous: p, active: active);
      }
      expect(seen, [(0, 1, 2), (1, 2, 3), (2, 3, 0), (3, 0, 1), (0, 1, 2)]);
    });

    test('tête-à-tête : alternance', () {
      final active = [true, true];
      var p = PositionRules.firstHand(button: 0, active: active);
      expect(p, pos(0, 0, 0, 1));
      p = PositionRules.nextHand(previous: p, active: active);
      expect(p, pos(1, 1, 1, 0));
      p = PositionRules.nextHand(previous: p, active: active);
      expect(p, pos(0, 0, 0, 1));
    });
  });

  group('Bouton mort après une élimination', () {
    final first = pos(0, 1, 1, 2); // main précédente : bouton 0, PB 1, GB 2

    test('élimination de la petite blind : bouton mort', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [true, false, true, true],
      );
      expect(next, pos(1, 2, 2, 3));
    });

    test('élimination de la grosse blind : petite blind morte', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [true, true, false, true],
      );
      expect(next, pos(1, 2, null, 3));
    });

    test('élimination du joueur qui devait payer la grosse blind', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [true, true, true, false],
      );
      expect(next, pos(1, 2, 2, 0));
    });

    test('personne ne saute sa grosse blind (8 joueurs, éliminations)', () {
      // Les éliminations retirent des joueurs ; chaque joueur restant doit
      // payer la grosse blind dans l'ordre des sièges, sans en sauter aucun.
      final active = List<bool>.filled(8, true);
      var p = PositionRules.firstHand(button: 5, active: active);
      final eliminations = {3: 6, 7: 1, 12: 2, 15: 0, 20: 4};
      for (var hand = 1; hand <= 30; hand++) {
        final toEliminate = eliminations[hand];
        if (toEliminate != null && toEliminate != p.bigBlind) {
          active[toEliminate] = false;
        }
        final next = PositionRules.nextHand(previous: p, active: active);
        // La nouvelle GB est le premier joueur actif après l'ancienne.
        expect(next.bigBlind, PositionRules.nextActive(p.bigBlind, active));
        expect(next.bigBlind, isNot(p.bigBlind));
        expect(active[next.bigBlind], isTrue);
        if (next.smallBlind != null) expect(active[next.smallBlind!], isTrue);
        p = next;
      }
    });
  });

  group('Passage au tête-à-tête', () {
    final first = pos(0, 1, 1, 2);

    test('le bouton (0) est éliminé', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [false, true, true],
      );
      // L'ancienne GB (2) devient bouton/PB, l'ancienne PB (1) devient GB.
      expect(next, pos(2, 2, 2, 1));
    });

    test('la petite blind (1) est éliminée', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [true, false, true],
      );
      expect(next, pos(2, 2, 2, 0));
    });

    test('la grosse blind (2) est éliminée', () {
      final next = PositionRules.nextHand(
        previous: first,
        active: [true, true, false],
      );
      expect(next, pos(1, 1, 1, 0));
    });
  });

  group('Dans une vraie partie', () {
    test('élimination de la petite blind puis bouton mort', () {
      // Main 1 : bouton 0, PB 1 (15 jetons), GB 2. Le siège 1 perd tout.
      final game = Game(
        config: TableConfig(),
        seats: const [
          SeatedPlayer(id: 'a', stack: 1000),
          SeatedPlayer(id: 'b', stack: 15),
          SeatedPlayer(id: 'c', stack: 1000),
          SeatedPlayer(id: 'd', stack: 1000),
        ],
        firstButtonSeat: 0,
        deckFactory: (hand) => hand == 1
            ? stackedDeck(
                dealOrder: [1, 2, 3, 0],
                hole: {1: '7c 2d', 2: 'Ah Ad'},
                board: 'Ks 9h 5c 3d 8s',
              )
            : stackedDeck(dealOrder: [2, 3, 0]),
      );
      final events = <GameEvent>[...game.startHand()];
      expect(game.hand!.buttonSeat, 0);
      events.addAll(game.act(3, const PlayerAction.fold()));
      events.addAll(game.act(0, const PlayerAction.fold()));
      events.addAll(game.act(1, const PlayerAction.allIn()));
      while (game.isHandInProgress) {
        events.addAll(game.advance());
      }
      final eliminated = events.whereType<PlayerEliminated>().single;
      expect((eliminated.playerId, eliminated.place), ('b', 4));
      expect(game.players[1].isEliminated, isTrue);
      expect(game.chipsCounted, game.totalChips);

      final second = [...game.startHand()];
      final hand = game.hand!;
      expect(hand.buttonSeat, 1); // bouton mort sur le siège vide
      expect(hand.smallBlindSeat, 2);
      expect(hand.bigBlindSeat, 3);
      expect(hand.toActSeat, 0);
      expect(second.whereType<HoleCardsDealt>().single.seatOrder, [2, 3, 0]);
    });
  });
}
