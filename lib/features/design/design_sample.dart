import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';
import '../table/table_ui.dart';

/// Main d'exemple des aperçus : un tirage couleur au flop, c'est à moi de
/// parler. [style] : mon apparence.
TableUi designSample({PlayerStyle? style}) {
  const names = ['Vous', 'Léa', 'Karim', 'Sofia', 'Tom'];
  const stacks = [1860, 2140, 1900, 1720, 2060];
  const bets = [0, 0, 60, 0, 0];
  SeatState seat(int i) => SeatState(
    seat: i,
    playerId: 'p$i',
    pseudo: names[i],
    stack: stacks[i],
    bet: bets[i],
    status: i == 4 ? SeatStatus.folded : SeatStatus.active,
    hasCards: i != 4,
    cards: null,
    connected: true,
    absent: false,
    timeBankMs: 60000,
  );
  const blinds = BlindLevel(10, 20);
  return TableUi(
    config: TableConfig(),
    remainingMs: (_) => 24000,
    myId: 'p0',
    styles: {'p0': ?style},
    mySeat: 0,
    myCards: Card.parseAll('JhTh'),
    looking: const {3},
    signals: true,
    request: const ActionRequestPayload(
      requestId: 1,
      handNumber: 7,
      seat: 0,
      options: ActionOptions(
        canCheck: false,
        callAmount: 60,
        callIsAllIn: false,
        canBet: false,
        canRaise: true,
        minRaiseTo: 120,
        maxRaiseTo: 1860,
        canAllIn: true,
        allInTo: 1860,
        currentBet: 60,
        committed: 0,
        stack: 1860,
        potTotal: 320,
        chipUnit: 5,
      ),
      deadline: 24000,
      remainingMs: 24000,
      timeBankMs: 60000,
      usingTimeBank: false,
    ),
    table: TableStatePayload(
      stateVersion: 1,
      gameNumber: 1,
      handNumber: 7,
      street: Street.flop,
      phase: WirePhase.betting,
      board: Card.parseAll('Qh9c4h'),
      pots: const [],
      potTotal: 320,
      currentBet: 60,
      buttonSeat: 1,
      smallBlindSeat: 2,
      bigBlindSeat: 3,
      level: const LevelInfo(
        index: 0,
        blinds: blinds,
        next: null,
        pendingIndex: 0,
        endsAt: null,
        remainingMs: null,
      ),
      paused: false,
      isOver: false,
      turn: const TurnInfo(
        seat: 0,
        deadline: 24000,
        remainingMs: 24000,
        usingTimeBank: false,
      ),
      nextHandAt: null,
      totalChips: 10000,
      seats: [for (var i = 0; i < 5; i++) seat(i)],
      events: const [],
    ),
  );
}
