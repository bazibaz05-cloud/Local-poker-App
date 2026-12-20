import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Toutes les cartes visibles dans la vue publique.
Set<Card> visibleCards(TableView view) => {
  ...view.board,
  for (final s in view.seats) ...?s.revealedCards,
};

/// Toutes les cartes présentes dans des événements publics.
Set<Card> cardsInEvents(Iterable<GameEvent> events) => {
  for (final e in events)
    ...switch (e) {
      CardsRevealed(:final hands) => hands.expand((h) => h.cards),
      BoardDealt(:final cards) => cards,
      ShowdownEvaluated(:final results) => results.expand((r) => r.rank.cards),
      PotAwarded(:final winningRank) => winningRank?.cards ?? const <Card>[],
      _ => const <Card>[],
    },
};

void main() {
  Game newGame() => Game(
    config: TableConfig(),
    seats: const [
      SeatedPlayer(id: 'a', stack: 1000),
      SeatedPlayer(id: 'b', stack: 1000),
      SeatedPlayer(id: 'c', stack: 1000),
    ],
    firstButtonSeat: 0,
    deckFactory: (_) => stackedDeck(
      dealOrder: [1, 2, 0],
      hole: {0: 'As Ah', 1: 'Ks Kh', 2: 'Qs Qh'},
      board: '2c 7d 9h 3s 4c',
    ),
  );

  test('avant la première main', () {
    final view = TableView.fromGame(newGame());
    expect(view.handNumber, 0);
    expect(view.street, isNull);
    expect(view.seats.length, 3);
    expect(view.seats.every((s) => s.status == SeatStatus.active), isTrue);
    expect(view.seats.every((s) => !s.hasCards), isTrue);
  });

  test('pendant la main : aucune carte privée dans la vue publique', () {
    final game = newGame();
    final events = game.startHand();
    final view = TableView.fromGame(game);
    final hidden = {for (final p in game.hand!.players) ...p.holeCards};
    expect(hidden.length, 6);
    expect(visibleCards(view).intersection(hidden), isEmpty);
    expect(cardsInEvents(events).intersection(hidden), isEmpty);
    expect(view.seats.every((s) => s.revealedCards == null), isTrue);
    expect(view.seats.every((s) => s.hasCards), isTrue);
    expect(view.toActSeat, 0);
    expect(view.seats[0].isToAct, isTrue);
    expect(view.seats[0].isButton, isTrue);
    expect(view.seats[1].isSmallBlind, isTrue);
    expect(view.seats[2].isBigBlind, isTrue);
    expect(view.seats[1].committedStreet, 10);
    expect(view.potTotal, 30);

    // Chaque joueur ne reçoit que ses propres cartes.
    expect(game.holeCardsOf('a'), Card.parseAll('As Ah'));
    expect(game.holeCardsOf('b'), Card.parseAll('Ks Kh'));
    expect(game.holeCardsOf('inconnu'), isEmpty);
  });

  test("un joueur couché n'est jamais montré, même à l'abattage", () {
    final game = newGame();
    final events = <GameEvent>[...game.startHand()];
    events.addAll(game.act(0, const PlayerAction.fold()));
    events.addAll(game.act(1, const PlayerAction.call()));
    events.addAll(game.act(2, const PlayerAction.check()));
    while (game.isHandInProgress) {
      final hand = game.hand!;
      events.addAll(
        hand.phase == HandPhase.waitingAdvance
            ? game.advance()
            : game.act(hand.toActSeat!, const PlayerAction.check()),
      );
    }
    final view = TableView.fromGame(game);
    expect(view.seats[0].revealedCards, isNull);
    expect(view.seats[0].status, SeatStatus.folded);
    expect(view.seats[1].revealedCards, Card.parseAll('Ks Kh'));
    expect(view.seats[2].revealedCards, Card.parseAll('Qs Qh'));
    final folded = Card.parseAll('As Ah').toSet();
    expect(cardsInEvents(events).intersection(folded), isEmpty);
    expect(visibleCards(view).intersection(folded), isEmpty);
  });

  test('tapis avant la fin : mains montrées, statut all-in', () {
    final game = newGame();
    game.startHand();
    game.act(0, const PlayerAction.allIn());
    game.act(1, const PlayerAction.fold());
    final events = game.act(2, const PlayerAction.allIn());
    expect(events.whereType<CardsRevealed>().single.hands.map((h) => h.seat), [
      2,
      0,
    ]);
    final view = TableView.fromGame(game);
    expect(view.seats[0].status, SeatStatus.allIn);
    expect(view.seats[0].revealedCards, Card.parseAll('As Ah'));
    expect(view.seats[1].revealedCards, isNull);
    expect(view.pots.single.amount, 2010);
  });

  test('après une élimination : statut éliminé', () {
    final game = newGame();
    game.startHand();
    game.act(0, const PlayerAction.fold());
    game.act(1, const PlayerAction.allIn());
    game.act(2, const PlayerAction.call());
    while (game.isHandInProgress) {
      game.advance();
    }
    final view = TableView.fromGame(game);
    // Les Rois battent les Dames : le siège 2 est éliminé.
    expect(view.seats[2].status, SeatStatus.eliminated);
    expect(view.seats[2].stack, 0);
    expect(view.seats[1].stack, 2000);
    expect(view.pots, isEmpty);
  });
}
