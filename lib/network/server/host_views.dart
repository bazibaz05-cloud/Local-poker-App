/// Projections du moteur vers le réseau : événements publics, abattage,
/// résultat de main. Aucune carte privée ne sort d'ici, sauf celles que le
/// moteur a déjà montrées.
library;

import 'package:poker_engine/poker_engine.dart';

import '../protocol/engine_wire.dart';
import '../protocol/error_code.dart';
import '../protocol/game_payloads.dart';
import '../protocol/table_event.dart';

/// Sièges dont la main reste cachée à l'abattage : les perdants. Le gagnant
/// d'un pot montre toujours ses cartes ; les autres choisissent.
///
/// Si les cartes étaient déjà retournées (tapis avant la fin), elles le
/// restent : l'ensemble est vide.
Set<int> muckedSeats(List<GameEvent> events) {
  final revealed = events.whereType<CardsRevealed>().firstOrNull;
  if (revealed == null || !events.any((e) => e is ShowdownEvaluated)) {
    return const {};
  }
  final winners = {
    for (final a in events.whereType<PotAwarded>())
      for (final s in a.shares) s.seat,
  };
  return {
    for (final h in revealed.hands)
      if (!winners.contains(h.seat)) h.seat,
  };
}

/// Événement public correspondant à un événement du moteur. Les mains des
/// sièges [mucked] n'y figurent pas.
TableEvent encodeGameEvent(GameEvent event, {Set<int> mucked = const {}}) =>
    switch (event) {
      HandStarted e => TableEvent(TableEventType.handStart, {
        'hand': e.handNumber,
        'button': e.buttonSeat,
        if (e.smallBlindSeat != null) 'sb': e.smallBlindSeat,
        'bb': e.bigBlindSeat,
        'sbAmount': e.blinds.smallBlind,
        'bbAmount': e.blinds.bigBlind,
        'seats': e.seats,
      }),
      LevelChanged e => TableEvent(TableEventType.levelUp, {
        'level': e.levelIndex,
        'sb': e.blinds.smallBlind,
        'bb': e.blinds.bigBlind,
      }),
      BlindPosted e => TableEvent(TableEventType.blinds, {
        'seat': e.seat,
        'blind': e.type == BlindType.small ? 'small' : 'big',
        'amount': e.amount,
        'allIn': e.isAllIn,
      }),
      HoleCardsDealt e => TableEvent(TableEventType.deal, {
        'seats': e.seatOrder,
      }),
      PlayerActed e => _acted(e),
      UncalledBetReturned e => TableEvent(TableEventType.uncalled, {
        'seat': e.seat,
        'amount': e.amount,
      }),
      BetsCollected e => TableEvent(TableEventType.collect, {
        'street': streetToWire(e.street),
        'amount': e.collected,
        'pots': [for (final p in e.pots) potToWire(p)],
      }),
      CardsRevealed e => TableEvent(TableEventType.reveal, {
        'hands': [
          for (final h in e.hands)
            if (!mucked.contains(h.seat))
              {'seat': h.seat, 'cards': cardsToWire(h.cards)},
        ],
      }),
      BoardDealt e => TableEvent(TableEventType.board, {
        'street': streetToWire(e.street),
        'cards': cardsToWire(e.cards),
        'board': cardsToWire(e.board),
      }),
      ShowdownEvaluated e => TableEvent(TableEventType.showdown, {
        'results': [
          for (final r in e.results)
            if (!mucked.contains(r.seat))
              {
                'seat': r.seat,
                'category': handCategoryToWire(r.rank.category),
                'label': r.rank.labelFr,
              },
        ],
      }),
      PotAwarded e => TableEvent(TableEventType.award, {
        'pot': e.potIndex,
        'amount': e.amount,
        'shares': [
          for (final s in e.shares) {'seat': s.seat, 'amount': s.amount},
        ],
        if (e.winningRank != null) 'label': e.winningRank!.labelFr,
      }),
      HandEnded e => TableEvent(TableEventType.handEnd, {
        'hand': e.handNumber,
        'showdown': e.wentToShowdown,
      }),
      PlayerEliminated e => TableEvent(TableEventType.eliminated, {
        'seat': e.seat,
        'playerId': e.playerId,
        'place': e.place,
      }),
      ChipsShared e => TableEvent(TableEventType.chipsShared, {
        'seat': e.seat,
        'shares': [
          for (final s in e.shares) {'seat': s.seat, 'amount': s.amount},
        ],
      }),
      PlayerRebought e => TableEvent(TableEventType.rebuy, {
        'seat': e.seat,
        'amount': e.amount,
      }),
      GameOver _ => const TableEvent(TableEventType.gameOver),
    };

TableEvent _acted(PlayerActed e) {
  final type = switch (e.kind) {
    ActionKind.fold => TableEventType.fold,
    ActionKind.check => TableEventType.check,
    ActionKind.call => TableEventType.call,
    ActionKind.bet => TableEventType.bet,
    ActionKind.raise || ActionKind.allIn => TableEventType.raise,
  };
  return TableEvent(type, {
    'seat': e.seat,
    if (e.amountAdded > 0) 'added': e.amountAdded,
    if (type != TableEventType.fold && type != TableEventType.check)
      'to': e.committedStreet,
    if (e.isAllIn) 'allIn': true,
    if (e.automatic) 'auto': true,
  });
}

/// Contenu de `SHOWDOWN` : mains montrées des sièges [seats], avec leurs
/// cartes.
ShowdownPayload buildShowdown(HandEngine hand, Iterable<int> seats) =>
    ShowdownPayload(
      handNumber: hand.handNumber,
      board: hand.board,
      hands: [
        for (final seat in seats)
          if (hand.player(seat) case final player?)
            _shownHand(player, hand.board),
      ],
    );

ShownHand _shownHand(HandPlayer player, List<Card> board) {
  final rank = HandEvaluator.evaluate([...player.holeCards, ...board]);
  return ShownHand(
    seat: player.seat,
    playerId: player.playerId,
    cards: player.holeCards,
    category: rank.category,
    label: rank.labelFr,
  );
}

/// Contenu de `HAND_RESULT`, à partir des événements de fin de main.
HandResultPayload buildHandResult(
  List<GameEvent> events,
  HandEnded ended, {
  required int? nextHandAt,
}) => HandResultPayload(
  handNumber: ended.handNumber,
  wentToShowdown: ended.wentToShowdown,
  pots: [
    for (final a in events.whereType<PotAwarded>())
      PotResult(
        index: a.potIndex,
        amount: a.amount,
        shares: [
          for (final s in a.shares) ShareResult(seat: s.seat, amount: s.amount),
        ],
        label: a.winningRank?.labelFr,
      ),
  ],
  stacks: ended.stacks,
  eliminated: [
    for (final e in events.whereType<PlayerEliminated>())
      Elimination(seat: e.seat, playerId: e.playerId, place: e.place),
  ],
  nextHandAt: nextHandAt,
);

/// Code d'erreur du protocole pour une règle enfreinte.
ErrorCode errorCodeFor(RuleViolation violation) => switch (violation) {
  RuleViolation.handNotBetting ||
  RuleViolation.unknownSeat => ErrorCode.actionPerimee,
  RuleViolation.notYourTurn => ErrorCode.pasVotreTour,
  RuleViolation.cannotCheck ||
  RuleViolation.nothingToCall ||
  RuleViolation.raiseNotAllowed ||
  RuleViolation.useRaise ||
  RuleViolation.useBet => ErrorCode.actionInterdite,
  RuleViolation.amountMissing ||
  RuleViolation.amountTooSmall ||
  RuleViolation.amountTooLarge ||
  RuleViolation.amountNotMultipleOfUnit => ErrorCode.montantInvalide,
};
