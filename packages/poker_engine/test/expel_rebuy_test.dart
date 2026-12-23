import 'dart:math';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

Game _game(List<int> stacks, {int button = 0, int seed = 1}) => Game(
  config: TableConfig(),
  seats: [
    for (final (i, s) in stacks.indexed) SeatedPlayer(id: 'p$i', stack: s),
  ],
  firstButtonSeat: button,
  random: Random(seed),
);

void _playOut(Game game) {
  while (game.isHandInProgress) {
    final hand = game.hand!;
    hand.phase == HandPhase.waitingAdvance
        ? game.advance()
        : game.timeout(hand.toActSeat!);
  }
}

void main() {
  group('Exclusion', () {
    test('entre deux mains : éliminé, jetons partagés entre les autres', () {
      final game = _game([1000, 1010, 1000, 1000])..startHand();
      _playOut(game);
      final before = [for (final p in game.players) p.stack];
      final events = game.expel(1);
      expect(events.whereType<PlayerEliminated>().single.place, 4);
      final shares = events.whereType<ChipsShared>().single.shares;
      expect(shares.fold(0, (s, e) => s + e.amount), before[1]);
      expect(game.players[1].stack, 0);
      expect(game.players[1].isEliminated, isTrue);
      expect(game.chipsCounted, game.totalChips);
      expect(game.totalChips, 4010);
      final parts = [for (final s in shares) s.amount]..sort();
      expect(parts.last - parts.first, lessThanOrEqualTo(5));
      expect(parts.every((p) => p % game.config.chipUnit == 0), isTrue);
      expect(game.expel(1), isEmpty);
    });

    test('pendant une main : couché à son tour, éliminé à la fin', () {
      final game = _game([1000, 1000, 1000])..startHand();
      final seat = game.hand!.toActSeat!;
      expect(game.expel(seat), isEmpty);
      expect(game.players[seat].isEliminated, isFalse);
      final acted = game.timeout(seat).whereType<PlayerActed>().first;
      expect(acted.kind, ActionKind.fold);
      _playOut(game);
      expect(game.players[seat].isEliminated, isTrue);
      expect(game.isOver, isFalse);
      expect(game.chipsCounted, 3000);
      game.startHand();
      expect(game.hand!.player(seat), isNull);
    });

    test('il se couche même quand il pourrait parler', () {
      final game = _game([1000, 1000])..startHand();
      game.act(game.hand!.toActSeat!, const PlayerAction.call());
      final bb = game.hand!.toActSeat!;
      expect(game.legalActionsFor(bb)!.canCheck, isTrue);
      game.expel(bb);
      expect(
        game.timeout(bb).whereType<PlayerActed>().single.kind,
        ActionKind.fold,
      );
      expect(game.isOver, isTrue);
      expect(game.players[1 - bb].stack, 2000);
      expect(game.players[1 - bb].finishPlace, 1);
    });

    test('avant la première main, même assis au bouton', () {
      final game = _game([1000, 1000, 1000])..expel(0);
      game.startHand();
      expect(game.hand!.buttonSeat, 1);
      expect(game.players[1].stack + game.players[2].stack, 3000);
    });

    test('un exclu qui gagne tout rend les jetons à son adversaire', () {
      for (var seed = 0; seed < 30; seed++) {
        final game = _game([1000, 1000], seed: seed)..startHand();
        game.act(game.hand!.toActSeat!, const PlayerAction.allIn());
        game.act(game.hand!.toActSeat!, const PlayerAction.call());
        game.expel(0);
        _playOut(game);
        expect(game.isOver, isTrue);
        expect(game.players[1].finishPlace, 1);
        expect(game.players[1].stack, 2000);
        expect(game.players[0].finishPlace, 2);
      }
    });
  });

  group('Nouvelle chance', () {
    /// Tapis de tout le monde jusqu'à ce qu'un joueur soit éliminé.
    Game bust(List<int> stacks, {int seed = 1}) {
      final game = _game(stacks, seed: seed);
      while (!game.players.any((p) => p.isEliminated)) {
        game.startHand();
        while (game.isHandInProgress) {
          final hand = game.hand!;
          if (hand.phase == HandPhase.waitingAdvance) {
            game.advance();
            continue;
          }
          final legal = game.legalActionsFor(hand.toActSeat!)!;
          game.act(
            hand.toActSeat!,
            legal.canAllIn
                ? const PlayerAction.allIn()
                : const PlayerAction.call(),
          );
        }
      }
      return game;
    }

    test('la partie finie reprend avec de nouveaux jetons', () {
      final game = bust([1000, 1000]);
      expect(game.isOver, isTrue);
      final loser = game.players.firstWhere((p) => p.isEliminated).seat;
      final event = game.rebuy(loser, 1000).single as PlayerRebought;
      expect((event.seat, event.amount), (loser, 1000));
      expect(game.isOver, isFalse);
      expect(game.players.every((p) => p.finishPlace == null), isTrue);
      expect(game.totalChips, 3000);
      expect(game.chipsCounted, 3000);
      game.startHand();
      expect(game.hand!.player(loser)!.startingStack, 1000);
    });

    test('refusée à un joueur en jeu ou exclu', () {
      final game = _game([1000, 1000, 1000])..expel(2);
      expect(() => game.rebuy(0, 1000), throwsStateError);
      expect(() => game.rebuy(2, 1000), throwsStateError);
    });

    test('exclusions et retours au hasard : places, jetons et bouton', () {
      for (var seed = 0; seed < 150; seed++) {
        final random = Random(seed);
        final n = 3 + random.nextInt(6);
        final game = _game(List.filled(n, 200), seed: seed);
        var expelled = 0;
        for (var hand = 0; hand < 60 && !game.isOver; hand++) {
          game.startHand();
          final h = game.hand!;
          if (h.players.length > 2) {
            expect(h.buttonSeat, isNot(h.bigBlindSeat), reason: '$seed/$hand');
            expect(h.buttonSeat, isNot(h.smallBlindSeat));
          }
          while (game.isHandInProgress) {
            if (random.nextInt(150) == 0 && expelled < n - 2) {
              expelled++;
              game.expel(random.nextInt(n));
            }
            if (h.phase == HandPhase.waitingAdvance) {
              game.advance();
              continue;
            }
            final seat = h.toActSeat!;
            final legal = game.legalActionsFor(seat)!;
            if (random.nextInt(4) == 0 && legal.canAllIn) {
              game.act(seat, const PlayerAction.allIn());
            } else {
              game.timeout(seat);
            }
          }
          expect(game.chipsCounted, game.totalChips);
          for (final p in game.players) {
            if (p.isEliminated && random.nextInt(3) == 0) {
              try {
                game.rebuy(p.seat, 200);
              } on StateError {
                // Exclu.
              }
            }
          }
          expect(game.chipsCounted, game.totalChips);
          final alive = game.players.where((p) => !p.isEliminated).length;
          for (final p in game.players.where((p) => p.isEliminated)) {
            expect(p.finishPlace, greaterThan(alive));
            expect(p.finishPlace, lessThanOrEqualTo(n));
          }
        }
      }
    });
  });
}
