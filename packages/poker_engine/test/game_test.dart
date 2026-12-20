import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Joue la main en cours jusqu'au bout en se couchant/checkant.
void playPassively(Game game) {
  while (game.isHandInProgress) {
    final hand = game.hand!;
    if (hand.phase == HandPhase.waitingAdvance) {
      game.advance();
    } else {
      game.timeout(hand.toActSeat!);
    }
  }
}

void main() {
  group('Création', () {
    test('placement et bouton tirés au sort, tapis de départ', () {
      final game = Game.create(
        config: TableConfig(startingStack: 1500),
        playerIds: ['a', 'b', 'c'],
        random: Random(3),
      );
      expect(game.players.map((p) => p.id).toSet(), {'a', 'b', 'c'});
      expect(game.players.every((p) => p.stack == 1500), isTrue);
      expect(game.totalChips, 4500);
      expect(game.handNumber, 0);
      expect(game.isHandInProgress, isFalse);
    });

    test(
      'joueurs en double, nombre de joueurs ou tapis invalides : erreur',
      () {
        expect(
          () => Game(
            config: TableConfig(),
            seats: const [
              SeatedPlayer(id: 'a', stack: 100),
              SeatedPlayer(id: 'a', stack: 100),
            ],
            firstButtonSeat: 0,
          ),
          throwsArgumentError,
        );
        expect(
          () => Game.create(config: TableConfig(), playerIds: ['seul']),
          throwsArgumentError,
        );
        expect(
          () => Game.create(
            config: TableConfig(),
            playerIds: List.generate(9, (i) => 'j$i'),
          ),
          throwsArgumentError,
        );
        expect(
          () => Game(
            config: TableConfig(),
            seats: const [
              SeatedPlayer(id: 'a', stack: 0),
              SeatedPlayer(id: 'b', stack: 100),
            ],
            firstButtonSeat: 0,
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('Déroulement', () {
    test('une main ne peut pas commencer pendant une autre', () {
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b'],
        random: Random(1),
      );
      game.startHand();
      expect(game.startHand, throwsStateError);
    });

    test('validate : null pour une action valide, raison sinon', () {
      // Régression : une action valide était signalée « aucune action attendue ».
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b', 'c'],
        random: Random(2),
      );
      game.startHand();
      final seat = game.hand!.toActSeat!;
      expect(game.validate(seat, const PlayerAction.call()), isNull);
      expect(
        game.validate(seat, const PlayerAction.check()),
        RuleViolation.cannotCheck,
      );
    });

    test('jouer sans main en cours : refusé', () {
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b'],
        random: Random(1),
      );
      expect(
        game.validate(0, const PlayerAction.fold()),
        RuleViolation.handNotBetting,
      );
      expect(
        () => game.act(0, const PlayerAction.fold()),
        throwsA(isA<PokerRuleException>()),
      );
    });

    test('changement de niveau : appliqué à la main suivante', () {
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b', 'c'],
        random: Random(5),
      );
      final first = game.startHand();
      expect(first.whereType<LevelChanged>(), isEmpty);
      expect(game.currentBlinds, const BlindLevel(10, 20));
      game.scheduleNextLevel();
      // La main en cours garde ses blinds.
      expect(game.hand!.blinds, const BlindLevel(10, 20));
      playPassively(game);
      final second = game.startHand();
      final changed = second.whereType<LevelChanged>().single;
      expect(changed.levelIndex, 1);
      expect(changed.blinds, const BlindLevel(15, 30));
      expect(second.whereType<BlindPosted>().map((b) => b.amount), [15, 30]);
      expect(game.nextBlinds, const BlindLevel(25, 50));
      game.scheduleLevel(999);
      expect(game.pendingLevelIndex, BlindStructure.standard.lastIndex);
    });

    test('blinds fixes : reste au premier niveau', () {
      final game = Game.create(
        config: TableConfig(
          blindStructure: BlindStructure.fixed(const BlindLevel(5, 10)),
        ),
        playerIds: ['a', 'b'],
        random: Random(5),
      );
      game.scheduleNextLevel();
      game.startHand();
      expect(game.currentBlinds, const BlindLevel(5, 10));
      expect(game.nextBlinds, isNull);
    });
  });

  group('Éliminations et fin de partie', () {
    test('tête-à-tête : fin de partie et classement', () {
      final game = Game(
        config: TableConfig(),
        seats: const [
          SeatedPlayer(id: 'a', stack: 1000),
          SeatedPlayer(id: 'b', stack: 1000),
        ],
        firstButtonSeat: 0,
        deckFactory: (_) => stackedDeck(
          dealOrder: [1, 0],
          hole: {0: '7c 2d', 1: 'Ah Ad'},
          board: 'Ks 9h 5c 3d 8s',
        ),
      );
      final events = <GameEvent>[...game.startHand()];
      events.addAll(game.act(0, const PlayerAction.allIn()));
      events.addAll(game.act(1, const PlayerAction.call()));
      while (game.isHandInProgress) {
        events.addAll(game.advance());
      }
      expect(game.isOver, isTrue);
      final over = events.whereType<GameOver>().single;
      expect(over.standings.map((s) => (s.playerId, s.place, s.stack)), [
        ('b', 1, 2000),
        ('a', 2, 0),
      ]);
      expect(game.startHand, throwsStateError);
      expect(game.players[1].finishPlace, 1);
    });

    test('éliminés sur la même main : le plus gros tapis de départ est mieux classé', () {
      final game = Game(
        config: TableConfig(),
        seats: const [
          SeatedPlayer(id: 'petit', stack: 100),
          SeatedPlayer(id: 'moyen', stack: 200),
          SeatedPlayer(id: 'gros', stack: 1000),
        ],
        firstButtonSeat: 0,
        deckFactory: (_) => stackedDeck(
          dealOrder: [1, 2, 0],
          hole: {0: '7c 2d', 1: '8c 3d', 2: 'Ah Ad'},
          board: 'Ks 9h 5c Jd Qs',
        ),
      );
      final events = <GameEvent>[...game.startHand()];
      events.addAll(game.act(0, const PlayerAction.allIn()));
      events.addAll(game.act(1, const PlayerAction.allIn()));
      events.addAll(game.act(2, const PlayerAction.call()));
      while (game.isHandInProgress) {
        events.addAll(game.advance());
      }
      final places = {
        for (final e in events.whereType<PlayerEliminated>())
          e.playerId: e.place,
      };
      expect(places, {'moyen': 2, 'petit': 3});
      expect(game.isOver, isTrue);
      expect(game.standings.first.playerId, 'gros');
    });

    test('à tapis de départ égal : même place', () {
      final game = Game(
        config: TableConfig(),
        seats: const [
          SeatedPlayer(id: 'x', stack: 100),
          SeatedPlayer(id: 'y', stack: 100),
          SeatedPlayer(id: 'z', stack: 1000),
          SeatedPlayer(id: 'w', stack: 1000),
        ],
        firstButtonSeat: 0,
        deckFactory: (_) => stackedDeck(
          dealOrder: [1, 2, 3, 0],
          hole: {0: '7c 2d', 1: '8c 3d', 2: 'Ah Ad', 3: '4c 6d'},
          board: 'Ks 9h 5c Jd Qs',
        ),
      );
      game.startHand();
      // Ordre : 3 (premier à parler), 0, 1 (PB), 2 (GB).
      game.act(3, const PlayerAction.fold());
      game.act(0, const PlayerAction.allIn());
      game.act(1, const PlayerAction.allIn());
      final events = <GameEvent>[...game.act(2, const PlayerAction.call())];
      while (game.isHandInProgress) {
        events.addAll(game.advance());
      }
      final places = {
        for (final e in events.whereType<PlayerEliminated>())
          e.playerId: e.place,
      };
      expect(places, {'x': 3, 'y': 3});
      expect(game.isOver, isFalse);
      expect(game.activePlayerCount, 2);
    });
  });

  group('Minuteur (temps écoulé)', () {
    test('face à une mise : se couche automatiquement', () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      final events = hand.timeout(0);
      final acted = events.whereType<PlayerActed>().single;
      expect(acted.kind, ActionKind.fold);
      expect(acted.automatic, isTrue);
    });

    test('sans mise à suivre : parole automatique', () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      hand.act(0, const PlayerAction.call());
      hand.act(1, const PlayerAction.call());
      final events = hand.timeout(2); // option de la grosse blind
      final acted = events.whereType<PlayerActed>().single;
      expect(acted.kind, ActionKind.check);
      expect(acted.automatic, isTrue);
      expect(hand.phase, HandPhase.waitingAdvance);
    });

    test("temps écoulé pour quelqu'un dont ce n'est pas le tour : refusé", () {
      final hand = startHand(stacks: [1000, 1000, 1000]);
      expect(
        () => hand.timeout(1),
        throwsA(
          isA<PokerRuleException>().having(
            (e) => e.violation,
            'violation',
            RuleViolation.notYourTurn,
          ),
        ),
      );
    });
  });

  group('Gardes et classement', () {
    HandEngine build({
      List<HandEntrant>? entrants,
      int button = 0,
      int? sb = 1,
      int bb = 2,
    }) => HandEngine(
      handNumber: 1,
      entrants:
          entrants ??
          const [
            HandEntrant(seat: 0, playerId: 'a', stack: 100),
            HandEntrant(seat: 1, playerId: 'b', stack: 100),
            HandEntrant(seat: 2, playerId: 'c', stack: 100),
          ],
      seatCount: 3,
      buttonSeat: button,
      smallBlindSeat: sb,
      bigBlindSeat: bb,
      blinds: const BlindLevel(10, 20),
      chipUnit: 1,
      deck: Deck.shuffled(Random(1)),
    );

    test('paramètres de main invalides refusés', () {
      expect(build, returnsNormally);
      expect(
        () => build(
          entrants: const [HandEntrant(seat: 0, playerId: 'a', stack: 100)],
        ),
        throwsArgumentError,
      );
      expect(
        () => build(
          entrants: const [
            HandEntrant(seat: 0, playerId: 'a', stack: 100),
            HandEntrant(seat: 5, playerId: 'b', stack: 100),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => build(
          entrants: const [
            HandEntrant(seat: 0, playerId: 'a', stack: 100),
            HandEntrant(seat: 1, playerId: 'b', stack: 0),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => build(
          entrants: const [
            HandEntrant(seat: 1, playerId: 'a', stack: 100),
            HandEntrant(seat: 1, playerId: 'b', stack: 100),
          ],
        ),
        throwsArgumentError,
      );
      expect(() => build(button: 3), throwsArgumentError);
      expect(() => build(sb: 2, bb: 2), throwsArgumentError);
      expect(() => build(bb: 7), throwsArgumentError);
      expect(
        () => Game(
          config: TableConfig(),
          seats: const [
            SeatedPlayer(id: 'a', stack: 100),
            SeatedPlayer(id: 'b', stack: 100),
          ],
          firstButtonSeat: 2,
        ),
        throwsArgumentError,
      );
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b'],
        random: Random(1),
      );
      expect(game.advance, throwsStateError);
    });

    test('classement en cours de main : les mises comptent dans le tapis', () {
      final game = Game.create(
        config: TableConfig(),
        playerIds: ['a', 'b', 'c'],
        random: Random(4),
      );
      game.startHand();
      final standings = game.standings;
      expect(standings.fold(0, (s, e) => s + e.stack), game.totalChips);
      expect(standings.every((s) => s.place == null), isTrue);
      final hand = game.hand!;
      expect(hand.player(hand.toActSeat!)!.hasActedThisStreet, isFalse);
    });
  });
}
