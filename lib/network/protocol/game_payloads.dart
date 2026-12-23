/// Contenus des messages de jeu : sièges, cartes privées, instantané de la
/// table, demandes et actions, abattage, résultats.
library;

import 'package:poker_engine/poker_engine.dart';

import '../util/json_fields.dart';
import 'engine_wire.dart';
import 'table_event.dart';

/// Attribution d'un siège au lancement.
final class SeatAssignment {
  /// Crée l'attribution.
  const SeatAssignment({
    required this.seat,
    required this.playerId,
    required this.pseudo,
    required this.stack,
  });

  /// Lit l'attribution.
  factory SeatAssignment.fromJson(Object? item) {
    final json = jsonItem(item);
    return SeatAssignment(
      seat: json.reqInt('seat', min: 0, max: 7),
      playerId: json.reqString('playerId', maxLength: 16),
      pseudo: json.reqString('pseudo', maxLength: 64),
      stack: json.reqInt('stack', min: 0),
    );
  }

  /// Numéro du siège.
  final int seat;

  /// Joueur assis.
  final String playerId;

  /// Pseudo du joueur.
  final String pseudo;

  /// Tapis de départ.
  final int stack;

  /// Représentation JSON.
  JsonMap toJson() => {
    'seat': seat,
    'playerId': playerId,
    'pseudo': pseudo,
    'stack': stack,
  };
}

/// `START_GAME` (hôte → tous) : la partie commence.
final class StartGamePayload {
  /// Crée le contenu.
  const StartGamePayload({
    required this.gameNumber,
    required this.config,
    required this.seats,
  });

  /// Lit le contenu.
  factory StartGamePayload.fromJson(JsonMap json) => StartGamePayload(
    gameNumber: json.reqInt('gameNumber', min: 1),
    config: tableConfigFromWire(json.reqMap('config')),
    seats: json.reqList('seats', SeatAssignment.fromJson, maxLength: 8),
  );

  /// Numéro de la partie à cette table (1, 2… si l'hôte relance).
  final int gameNumber;

  /// Configuration (blinds, jetons, minuteurs).
  final TableConfig config;

  /// Sièges, par numéro croissant.
  final List<SeatAssignment> seats;

  /// Représentation JSON.
  JsonMap toJson() => {
    'gameNumber': gameNumber,
    'config': config.toJson(),
    'seats': [for (final s in seats) s.toJson()],
  };
}

/// `DEAL_PRIVATE` (hôte → un joueur) : ses deux cartes.
final class DealPrivatePayload {
  /// Crée le contenu.
  const DealPrivatePayload({required this.handNumber, required this.cards});

  /// Lit le contenu.
  factory DealPrivatePayload.fromJson(JsonMap json) {
    final cards = cardsFromWire(json, 'cards', maxLength: 2);
    if (cards.length != 2) throw const FormatException('Deux cartes attendues');
    return DealPrivatePayload(
      handNumber: json.reqInt('handNumber', min: 1),
      cards: cards,
    );
  }

  /// Main concernée.
  final int handNumber;

  /// Les deux cartes du joueur.
  final List<Card> cards;

  /// Représentation JSON.
  JsonMap toJson() => {'handNumber': handNumber, 'cards': cardsToWire(cards)};
}

/// Niveau de blinds affiché.
final class LevelInfo {
  /// Crée l'information.
  const LevelInfo({
    required this.index,
    required this.blinds,
    required this.next,
    required this.pendingIndex,
    required this.endsAt,
    required this.remainingMs,
  });

  /// Lit l'information.
  factory LevelInfo.fromJson(JsonMap json) {
    final nextSb = json.optInt('nextSb', min: 0);
    final nextBb = json.optInt('nextBb', min: 0);
    return LevelInfo(
      index: json.reqInt('index', min: 0),
      blinds: BlindLevel(json.reqInt('sb', min: 0), json.reqInt('bb', min: 1)),
      next: nextSb == null || nextBb == null
          ? null
          : BlindLevel(nextSb, nextBb),
      pendingIndex: json.reqInt('pending', min: 0),
      endsAt: json.optInt('endsAt'),
      remainingMs: json.optInt('remainingMs', min: 0),
    );
  }

  /// Index du niveau en cours.
  final int index;

  /// Blinds en cours.
  final BlindLevel blinds;

  /// Blinds du niveau suivant, s'il y en a un.
  final BlindLevel? next;

  /// Niveau qui s'appliquera à la prochaine main.
  final int pendingIndex;

  /// Fin du niveau (heure de l'hôte), si les blinds augmentent et que la
  /// partie n'est pas en pause.
  final int? endsAt;

  /// Temps restant figé pendant une pause.
  final int? remainingMs;

  /// Représentation JSON.
  JsonMap toJson() => {
    'index': index,
    'sb': blinds.smallBlind,
    'bb': blinds.bigBlind,
    if (next != null) 'nextSb': next!.smallBlind,
    if (next != null) 'nextBb': next!.bigBlind,
    'pending': pendingIndex,
    if (endsAt != null) 'endsAt': endsAt,
    if (remainingMs != null) 'remainingMs': remainingMs,
  };
}

/// Joueur qui doit parler, vu de tous (sans ses actions légales).
final class TurnInfo {
  /// Crée l'information.
  const TurnInfo({
    required this.seat,
    required this.deadline,
    required this.remainingMs,
    required this.usingTimeBank,
  });

  /// Lit l'information.
  factory TurnInfo.fromJson(JsonMap json) => TurnInfo(
    seat: json.reqInt('seat', min: 0, max: 7),
    deadline: json.reqInt('deadline'),
    remainingMs: json.reqInt('remainingMs', min: 0),
    usingTimeBank: json.reqBool('usingTimeBank'),
  );

  /// Siège qui doit parler.
  final int seat;

  /// Échéance (heure de l'hôte).
  final int deadline;

  /// Temps restant au moment de l'envoi (figé pendant une pause).
  final int remainingMs;

  /// Vrai si la banque de temps est en cours d'utilisation.
  final bool usingTimeBank;

  /// Représentation JSON.
  JsonMap toJson() => {
    'seat': seat,
    'deadline': deadline,
    'remainingMs': remainingMs,
    'usingTimeBank': usingTimeBank,
  };
}

/// Un siège dans l'instantané public.
final class SeatState {
  /// Crée l'état du siège.
  const SeatState({
    required this.seat,
    required this.playerId,
    required this.pseudo,
    required this.stack,
    required this.bet,
    required this.status,
    required this.hasCards,
    required this.cards,
    required this.connected,
    required this.absent,
    required this.timeBankMs,
  });

  /// Lit l'état du siège.
  factory SeatState.fromJson(Object? item) {
    final json = jsonItem(item);
    final shown = json['cards'] == null
        ? null
        : cardsFromWire(json, 'cards', maxLength: 2);
    return SeatState(
      seat: json.reqInt('seat', min: 0, max: 7),
      playerId: json.reqString('id', maxLength: 16),
      pseudo: json.reqString('pseudo', maxLength: 64),
      stack: json.reqInt('stack', min: 0),
      bet: json.reqInt('bet', min: 0),
      status: json.reqEnum('status', seatStatusFromWire),
      hasCards: json.reqBool('hasCards'),
      cards: shown,
      connected: json.reqBool('connected'),
      absent: json.reqBool('absent'),
      timeBankMs: json.reqInt('timeBankMs', min: 0),
    );
  }

  /// Numéro du siège.
  final int seat;

  /// Joueur assis.
  final String playerId;

  /// Pseudo.
  final String pseudo;

  /// Tapis restant (hors mises).
  final int stack;

  /// Mise sur le tour en cours.
  final int bet;

  /// Statut dans la main.
  final SeatStatus status;

  /// Vrai si le joueur a des cartes en main (non couché).
  final bool hasCards;

  /// Cartes montrées, ou `null` si elles sont cachées.
  final List<Card>? cards;

  /// Vrai si le joueur est connecté.
  final bool connected;

  /// Vrai si le joueur est absent (actions automatiques).
  final bool absent;

  /// Banque de temps restante.
  final int timeBankMs;

  /// Représentation JSON.
  JsonMap toJson() => {
    'seat': seat,
    'id': playerId,
    'pseudo': pseudo,
    'stack': stack,
    'bet': bet,
    'status': seatStatusToWire(status),
    'hasCards': hasCards,
    if (cards != null) 'cards': cardsToWire(cards!),
    'connected': connected,
    'absent': absent,
    'timeBankMs': timeBankMs,
  };
}

/// `TABLE_STATE` (hôte → tous) : instantané public complet et événements
/// depuis la version précédente.
final class TableStatePayload {
  /// Crée l'instantané.
  const TableStatePayload({
    required this.stateVersion,
    required this.gameNumber,
    required this.handNumber,
    required this.street,
    required this.phase,
    required this.board,
    required this.pots,
    required this.potTotal,
    required this.currentBet,
    required this.buttonSeat,
    required this.smallBlindSeat,
    required this.bigBlindSeat,
    required this.level,
    required this.paused,
    required this.isOver,
    required this.turn,
    required this.nextHandAt,
    required this.totalChips,
    required this.seats,
    required this.events,
    this.rebuyAsks = const {},
  });

  /// Lit l'instantané.
  factory TableStatePayload.fromJson(JsonMap json) {
    final street = json.optString('street', maxLength: 16);
    final phase = json.optString('phase', maxLength: 16);
    final turn = json.optMap('turn');
    return TableStatePayload(
      stateVersion: json.reqInt('stateVersion', min: 0),
      gameNumber: json.reqInt('gameNumber', min: 0),
      handNumber: json.reqInt('handNumber', min: 0),
      street: street == null ? null : streetFromWire(street),
      phase: phase == null ? null : WirePhase.fromWire(phase),
      board: cardsFromWire(json, 'board', maxLength: 5),
      pots: json.reqList('pots', potFromWire, maxLength: 8),
      potTotal: json.reqInt('potTotal', min: 0),
      currentBet: json.reqInt('currentBet', min: 0),
      buttonSeat: json.optInt('button', min: 0, max: 7),
      smallBlindSeat: json.optInt('sb', min: 0, max: 7),
      bigBlindSeat: json.optInt('bb', min: 0, max: 7),
      level: LevelInfo.fromJson(json.reqMap('level')),
      paused: json.reqBool('paused'),
      isOver: json.reqBool('over'),
      turn: turn == null ? null : TurnInfo.fromJson(turn),
      nextHandAt: json.optInt('nextHandAt'),
      totalChips: json.reqInt('totalChips', min: 0),
      seats: json.reqList('seats', SeatState.fromJson, maxLength: 8),
      events: [
        for (final e in json.optList('events', (item) => item, maxLength: 256))
          ?TableEvent.tryFromJson(e),
      ],
      rebuyAsks: json['rebuyAsks'] == null
          ? const {}
          : json.reqIntList('rebuyAsks', maxLength: 8).toSet(),
    );
  }

  /// Version de l'état, qui augmente de 1 à chaque envoi.
  final int stateVersion;

  /// Numéro de la partie.
  final int gameNumber;

  /// Numéro de la main (0 avant la première).
  final int handNumber;

  /// Tour d'enchères, ou `null` avant la première main.
  final Street? street;

  /// Phase de la main, ou `null` avant la première main.
  final WirePhase? phase;

  /// Cartes communes.
  final List<Card> board;

  /// Pots constitués (hors mises du tour).
  final List<Pot> pots;

  /// Total en jeu (pots et mises du tour).
  final int potTotal;

  /// Mise à suivre sur ce tour.
  final int currentBet;

  /// Siège du bouton.
  final int? buttonSeat;

  /// Siège de la petite blind (`null` si elle est morte).
  final int? smallBlindSeat;

  /// Siège de la grosse blind.
  final int? bigBlindSeat;

  /// Niveau de blinds.
  final LevelInfo level;

  /// Vrai si l'hôte a mis la partie en pause.
  final bool paused;

  /// Vrai si la partie est terminée.
  final bool isOver;

  /// Joueur qui doit parler, ou `null`.
  final TurnInfo? turn;

  /// Début de la main suivante (heure de l'hôte), entre deux mains.
  final int? nextHandAt;

  /// Total des jetons de la partie (augmente avec une nouvelle chance).
  final int totalChips;

  /// Sièges, par numéro croissant.
  final List<SeatState> seats;

  /// Événements depuis la version précédente.
  final List<TableEvent> events;

  /// Sièges qui attendent la réponse de l'hôte pour une nouvelle chance.
  final Set<int> rebuyAsks;

  /// Siège du joueur [playerId], s'il est assis.
  SeatState? seatOf(String playerId) {
    for (final s in seats) {
      if (s.playerId == playerId) return s;
    }
    return null;
  }

  /// Somme des tapis et du pot : doit toujours valoir [totalChips].
  int get chipsAccounted => seats.fold(0, (sum, s) => sum + s.stack) + potTotal;

  /// Représentation JSON.
  JsonMap toJson() => {
    'stateVersion': stateVersion,
    'gameNumber': gameNumber,
    'handNumber': handNumber,
    if (street != null) 'street': streetToWire(street!),
    if (phase != null) 'phase': phase!.wire,
    'board': cardsToWire(board),
    'pots': [for (final p in pots) potToWire(p)],
    'potTotal': potTotal,
    'currentBet': currentBet,
    if (buttonSeat != null) 'button': buttonSeat,
    if (smallBlindSeat != null) 'sb': smallBlindSeat,
    if (bigBlindSeat != null) 'bb': bigBlindSeat,
    'level': level.toJson(),
    'paused': paused,
    'over': isOver,
    if (turn != null) 'turn': turn!.toJson(),
    if (nextHandAt != null) 'nextHandAt': nextHandAt,
    'totalChips': totalChips,
    'seats': [for (final s in seats) s.toJson()],
    'events': [for (final e in events) e.toJson()],
    if (rebuyAsks.isNotEmpty) 'rebuyAsks': rebuyAsks.toList(),
  };
}

/// Actions légales envoyées au joueur qui doit parler.
final class ActionOptions {
  /// Crée les options.
  const ActionOptions({
    required this.canCheck,
    required this.callAmount,
    required this.callIsAllIn,
    required this.canBet,
    required this.canRaise,
    required this.minRaiseTo,
    required this.maxRaiseTo,
    required this.canAllIn,
    required this.allInTo,
    required this.currentBet,
    required this.committed,
    required this.stack,
    required this.potTotal,
    required this.chipUnit,
  });

  /// Options correspondant aux actions légales du moteur.
  factory ActionOptions.fromLegal(LegalActions legal) => ActionOptions(
    canCheck: legal.canCheck,
    callAmount: legal.callAmount,
    callIsAllIn: legal.callIsAllIn,
    canBet: legal.canBet,
    canRaise: legal.canRaise,
    minRaiseTo: legal.minRaiseTo,
    maxRaiseTo: legal.maxRaiseTo,
    canAllIn: legal.canAllIn,
    allInTo: legal.allInTo,
    currentBet: legal.currentBet,
    committed: legal.committed,
    stack: legal.stack,
    potTotal: legal.potTotal,
    chipUnit: legal.chipUnit,
  );

  /// Lit les options.
  factory ActionOptions.fromJson(JsonMap json) => ActionOptions(
    canCheck: json.reqBool('canCheck'),
    callAmount: json.reqInt('callAmount', min: 0),
    callIsAllIn: json.reqBool('callIsAllIn'),
    canBet: json.reqBool('canBet'),
    canRaise: json.reqBool('canRaise'),
    minRaiseTo: json.reqInt('minRaiseTo', min: 0),
    maxRaiseTo: json.reqInt('maxRaiseTo', min: 0),
    canAllIn: json.reqBool('canAllIn'),
    allInTo: json.reqInt('allInTo', min: 0),
    currentBet: json.reqInt('currentBet', min: 0),
    committed: json.reqInt('committed', min: 0),
    stack: json.reqInt('stack', min: 0),
    potTotal: json.reqInt('pot', min: 0),
    chipUnit: json.reqInt('unit', min: 1),
  );

  /// Parole possible.
  final bool canCheck;

  /// Montant à ajouter pour suivre (0 si parole possible).
  final int callAmount;

  /// Vrai si suivre met le joueur à tapis.
  final bool callIsAllIn;

  /// Mise possible (personne n'a misé sur ce tour).
  final bool canBet;

  /// Relance possible.
  final bool canRaise;

  /// Montant minimal « à » d'une mise ou relance.
  final int minRaiseTo;

  /// Montant maximal « à » (tapis).
  final int maxRaiseTo;

  /// Tapis possible.
  final bool canAllIn;

  /// Montant « à » du tapis.
  final int allInTo;

  /// Mise à suivre sur ce tour.
  final int currentBet;

  /// Déjà misé par le joueur sur ce tour.
  final int committed;

  /// Tapis du joueur (hors mise du tour).
  final int stack;

  /// Total en jeu.
  final int potTotal;

  /// Unité de jeton : tout montant doit en être un multiple.
  final int chipUnit;

  /// Actions proposées, dans l'ordre d'affichage.
  List<ActionKind> get kinds => [
    ActionKind.fold,
    if (canCheck) ActionKind.check else if (callAmount > 0) ActionKind.call,
    if (canBet) ActionKind.bet,
    if (canRaise) ActionKind.raise,
    if (canAllIn) ActionKind.allIn,
  ];

  /// Représentation JSON.
  JsonMap toJson() => {
    'canCheck': canCheck,
    'callAmount': callAmount,
    'callIsAllIn': callIsAllIn,
    'canBet': canBet,
    'canRaise': canRaise,
    'minRaiseTo': minRaiseTo,
    'maxRaiseTo': maxRaiseTo,
    'canAllIn': canAllIn,
    'allInTo': allInTo,
    'currentBet': currentBet,
    'committed': committed,
    'stack': stack,
    'pot': potTotal,
    'unit': chipUnit,
  };
}

/// `ACTION_REQUEST` (hôte → joueur qui doit parler).
final class ActionRequestPayload {
  /// Crée la demande.
  const ActionRequestPayload({
    required this.requestId,
    required this.handNumber,
    required this.seat,
    required this.options,
    required this.deadline,
    required this.remainingMs,
    required this.timeBankMs,
    required this.usingTimeBank,
  });

  /// Lit la demande.
  factory ActionRequestPayload.fromJson(JsonMap json) => ActionRequestPayload(
    requestId: json.reqInt('requestId', min: 1),
    handNumber: json.reqInt('handNumber', min: 1),
    seat: json.reqInt('seat', min: 0, max: 7),
    options: ActionOptions.fromJson(json.reqMap('legal')),
    deadline: json.reqInt('deadline'),
    remainingMs: json.reqInt('remainingMs', min: 0),
    timeBankMs: json.reqInt('timeBankMs', min: 0),
    usingTimeBank: json.reqBool('usingTimeBank'),
  );

  /// Identifiant de la demande, à renvoyer dans `PLAYER_ACTION`.
  final int requestId;

  /// Main concernée.
  final int handNumber;

  /// Siège du joueur.
  final int seat;

  /// Actions légales.
  final ActionOptions options;

  /// Échéance (heure de l'hôte).
  final int deadline;

  /// Temps restant au moment de l'envoi.
  final int remainingMs;

  /// Banque de temps restante (hors temps déjà consommé de cette demande).
  final int timeBankMs;

  /// Vrai si l'échéance inclut la banque de temps.
  final bool usingTimeBank;

  /// Représentation JSON.
  JsonMap toJson() => {
    'requestId': requestId,
    'handNumber': handNumber,
    'seat': seat,
    'legal': options.toJson(),
    'deadline': deadline,
    'remainingMs': remainingMs,
    'timeBankMs': timeBankMs,
    'usingTimeBank': usingTimeBank,
  };
}

/// `PLAYER_ACTION` (client → hôte).
final class PlayerActionPayload {
  /// Crée l'action.
  const PlayerActionPayload({
    required this.requestId,
    required this.handNumber,
    required this.kind,
    this.amount,
    this.amountMalformed = false,
  });

  /// Action correspondant à [action] du moteur.
  factory PlayerActionPayload.fromAction({
    required int requestId,
    required int handNumber,
    required PlayerAction action,
  }) => PlayerActionPayload(
    requestId: requestId,
    handNumber: handNumber,
    kind: action.kind,
    amount: action.amount,
  );

  /// Lit l'action. Un montant présent mais qui n'est pas un entier positif
  /// est signalé par [amountMalformed] (l'hôte répond `MONTANT_INVALIDE`).
  factory PlayerActionPayload.fromJson(JsonMap json) {
    final raw = json['amount'];
    final malformed = raw != null && (raw is! int || raw < 0);
    return PlayerActionPayload(
      requestId: json.reqInt('requestId'),
      handNumber: json.reqInt('handNumber'),
      kind: json.reqEnum('kind', actionKindFromWire),
      amount: raw is int && raw >= 0 ? raw : null,
      amountMalformed: malformed,
    );
  }

  /// Demande à laquelle l'action répond.
  final int requestId;

  /// Main concernée.
  final int handNumber;

  /// Type d'action.
  final ActionKind kind;

  /// Montant « à » (mise ou relance).
  final int? amount;

  /// Vrai si le montant reçu n'était pas un entier positif.
  final bool amountMalformed;

  /// Action du moteur correspondante.
  PlayerAction toAction() => PlayerAction.of(kind, amount);

  /// Représentation JSON.
  JsonMap toJson() => {
    'requestId': requestId,
    'handNumber': handNumber,
    'kind': actionKindToWire(kind),
    if (amount != null) 'amount': amount,
  };
}

/// Main montrée à l'abattage.
final class ShownHand {
  /// Crée la main.
  const ShownHand({
    required this.seat,
    required this.playerId,
    required this.cards,
    required this.category,
    required this.label,
  });

  /// Lit la main.
  factory ShownHand.fromJson(Object? item) {
    final json = jsonItem(item);
    return ShownHand(
      seat: json.reqInt('seat', min: 0, max: 7),
      playerId: json.reqString('playerId', maxLength: 16),
      cards: cardsFromWire(json, 'cards', maxLength: 2),
      category: json.reqEnum('category', handCategoryFromWire),
      label: json.reqString('label', maxLength: 128),
    );
  }

  /// Siège.
  final int seat;

  /// Joueur.
  final String playerId;

  /// Cartes privées.
  final List<Card> cards;

  /// Catégorie de la meilleure main.
  final HandCategory category;

  /// Libellé en français (« Full aux Rois par les Dames »).
  final String label;

  /// Représentation JSON.
  JsonMap toJson() => {
    'seat': seat,
    'playerId': playerId,
    'cards': cardsToWire(cards),
    'category': handCategoryToWire(category),
    'label': label,
  };
}

/// `SHOWDOWN` (hôte → tous) : mains des joueurs encore en lice.
final class ShowdownPayload {
  /// Crée le contenu.
  const ShowdownPayload({
    required this.handNumber,
    required this.board,
    required this.hands,
  });

  /// Lit le contenu.
  factory ShowdownPayload.fromJson(JsonMap json) => ShowdownPayload(
    handNumber: json.reqInt('handNumber', min: 1),
    board: cardsFromWire(json, 'board', maxLength: 5),
    hands: json.reqList('hands', ShownHand.fromJson, maxLength: 8),
  );

  /// Main concernée.
  final int handNumber;

  /// Tableau complet.
  final List<Card> board;

  /// Mains montrées, dans l'ordre d'abattage.
  final List<ShownHand> hands;

  /// Représentation JSON.
  JsonMap toJson() => {
    'handNumber': handNumber,
    'board': cardsToWire(board),
    'hands': [for (final h in hands) h.toJson()],
  };
}

/// Part d'un pot attribuée à un siège.
final class ShareResult {
  /// Crée la part.
  const ShareResult({required this.seat, required this.amount});

  /// Lit la part.
  factory ShareResult.fromJson(Object? item) {
    final json = jsonItem(item);
    return ShareResult(
      seat: json.reqInt('seat', min: 0, max: 7),
      amount: json.reqInt('amount', min: 0),
    );
  }

  /// Siège gagnant.
  final int seat;

  /// Montant gagné.
  final int amount;

  /// Représentation JSON.
  JsonMap toJson() => {'seat': seat, 'amount': amount};
}

/// Résultat d'un pot.
final class PotResult {
  /// Crée le résultat.
  const PotResult({
    required this.index,
    required this.amount,
    required this.shares,
    required this.label,
  });

  /// Lit le résultat.
  factory PotResult.fromJson(Object? item) {
    final json = jsonItem(item);
    return PotResult(
      index: json.reqInt('index', min: 0),
      amount: json.reqInt('amount', min: 0),
      shares: json.reqList('shares', ShareResult.fromJson, maxLength: 8),
      label: json.optString('label', maxLength: 128),
    );
  }

  /// 0 pour le pot principal, puis 1, 2… pour les pots secondaires.
  final int index;

  /// Montant du pot.
  final int amount;

  /// Parts des gagnants.
  final List<ShareResult> shares;

  /// Main gagnante, ou `null` si tout le monde s'est couché.
  final String? label;

  /// Représentation JSON.
  JsonMap toJson() => {
    'index': index,
    'amount': amount,
    'shares': [for (final s in shares) s.toJson()],
    if (label != null) 'label': label,
  };
}

/// Élimination d'un joueur.
final class Elimination {
  /// Crée l'élimination.
  const Elimination({
    required this.seat,
    required this.playerId,
    required this.place,
  });

  /// Lit l'élimination.
  factory Elimination.fromJson(Object? item) {
    final json = jsonItem(item);
    return Elimination(
      seat: json.reqInt('seat', min: 0, max: 7),
      playerId: json.reqString('playerId', maxLength: 16),
      place: json.reqInt('place', min: 1, max: 8),
    );
  }

  /// Siège.
  final int seat;

  /// Joueur.
  final String playerId;

  /// Place finale.
  final int place;

  /// Représentation JSON.
  JsonMap toJson() => {'seat': seat, 'playerId': playerId, 'place': place};
}

/// `HAND_RESULT` (hôte → tous) : pots, tapis et éliminations.
final class HandResultPayload {
  /// Crée le résultat.
  const HandResultPayload({
    required this.handNumber,
    required this.wentToShowdown,
    required this.pots,
    required this.stacks,
    required this.eliminated,
    required this.nextHandAt,
  });

  /// Lit le résultat.
  factory HandResultPayload.fromJson(JsonMap json) {
    final stacksJson = json.reqMap('stacks');
    final stacks = <int, int>{};
    for (final entry in stacksJson.entries) {
      final seat = int.tryParse(entry.key);
      final stack = entry.value;
      if (seat == null || seat < 0 || seat > 7 || stack is! int || stack < 0) {
        throw const FormatException('Champ « stacks » invalide');
      }
      stacks[seat] = stack;
    }
    return HandResultPayload(
      handNumber: json.reqInt('handNumber', min: 1),
      wentToShowdown: json.reqBool('showdown'),
      pots: json.reqList('pots', PotResult.fromJson, maxLength: 8),
      stacks: Map.unmodifiable(stacks),
      eliminated: json.reqList(
        'eliminated',
        Elimination.fromJson,
        maxLength: 8,
      ),
      nextHandAt: json.optInt('nextHandAt'),
    );
  }

  /// Main concernée.
  final int handNumber;

  /// Vrai si la main s'est terminée par un abattage.
  final bool wentToShowdown;

  /// Pots, du dernier pot secondaire au pot principal (ordre d'attribution).
  final List<PotResult> pots;

  /// Tapis après la main, par siège.
  final Map<int, int> stacks;

  /// Joueurs éliminés sur cette main.
  final List<Elimination> eliminated;

  /// Début prévu de la main suivante (heure de l'hôte), ou `null` en fin de
  /// partie.
  final int? nextHandAt;

  /// Représentation JSON.
  JsonMap toJson() => {
    'handNumber': handNumber,
    'showdown': wentToShowdown,
    'pots': [for (final p in pots) p.toJson()],
    'stacks': {for (final e in stacks.entries) '${e.key}': e.value},
    'eliminated': [for (final e in eliminated) e.toJson()],
    if (nextHandAt != null) 'nextHandAt': nextHandAt,
  };
}

/// Ligne du classement final.
final class StandingResult {
  /// Crée la ligne.
  const StandingResult({
    required this.playerId,
    required this.pseudo,
    required this.seat,
    required this.stack,
    required this.place,
  });

  /// Lit la ligne.
  factory StandingResult.fromJson(Object? item) {
    final json = jsonItem(item);
    return StandingResult(
      playerId: json.reqString('playerId', maxLength: 16),
      pseudo: json.reqString('pseudo', maxLength: 64),
      seat: json.reqInt('seat', min: 0, max: 7),
      stack: json.reqInt('stack', min: 0),
      place: json.reqInt('place', min: 1, max: 8),
    );
  }

  /// Joueur.
  final String playerId;

  /// Pseudo.
  final String pseudo;

  /// Siège.
  final int seat;

  /// Tapis final.
  final int stack;

  /// Place (1 = vainqueur).
  final int place;

  /// Représentation JSON.
  JsonMap toJson() => {
    'playerId': playerId,
    'pseudo': pseudo,
    'seat': seat,
    'stack': stack,
    'place': place,
  };
}

/// `GAME_OVER` (hôte → tous) : classement final.
final class GameOverPayload {
  /// Crée le contenu.
  const GameOverPayload({required this.gameNumber, required this.standings});

  /// Lit le contenu.
  factory GameOverPayload.fromJson(JsonMap json) => GameOverPayload(
    gameNumber: json.reqInt('gameNumber', min: 1),
    standings: json.reqList('standings', StandingResult.fromJson, maxLength: 8),
  );

  /// Numéro de la partie.
  final int gameNumber;

  /// Classement, du premier au dernier.
  final List<StandingResult> standings;

  /// Représentation JSON.
  JsonMap toJson() => {
    'gameNumber': gameNumber,
    'standings': [for (final s in standings) s.toJson()],
  };
}

/// `LOOK` (client → hôte) : le joueur regarde ses cartes, ou arrête.
final class LookPayload {
  /// Crée le contenu.
  const LookPayload({required this.looking});

  /// Lit le contenu.
  factory LookPayload.fromJson(JsonMap json) =>
      LookPayload(looking: json.reqBool('looking'));

  /// Vrai tant que les cartes sont levées.
  final bool looking;

  /// Représentation JSON.
  JsonMap toJson() => {'looking': looking};
}

/// `LOOKING` (hôte → tous) : sièges des joueurs qui regardent leurs cartes.
final class LookingPayload {
  /// Crée le contenu.
  const LookingPayload({required this.handNumber, required this.seats});

  /// Lit le contenu.
  factory LookingPayload.fromJson(JsonMap json) => LookingPayload(
    handNumber: json.reqInt('handNumber', min: 0),
    seats: json
        .reqList(
          'seats',
          (item) => item is int && item >= 0 && item <= 7
              ? item
              : throw const FormatException('Siège invalide'),
          maxLength: 8,
        )
        .toSet(),
  );

  /// Main concernée.
  final int handNumber;

  /// Sièges.
  final Set<int> seats;

  /// Représentation JSON.
  JsonMap toJson() => {
    'handNumber': handNumber,
    'seats': [...seats]..sort(),
  };
}

/// Geste d'un joueur, vu par toute la table. Sans effet sur le jeu.
enum TableGesture {
  /// Pouce levé.
  thumb,

  /// Saluer.
  wave,

  /// Tambouriner.
  drum,

  /// Rouler un jeton entre ses doigts.
  chip,

  /// Applaudir.
  clap,

  /// Taper du poing sur la table.
  fist,

  /// Fumer le cigare.
  smoke,

  /// Boire une gorgée.
  drink,

  /// Roter.
  burp;

  /// Lit un geste ; `null` s'il vient d'une version plus récente.
  static TableGesture? fromWire(String wire) => values.asNameMap()[wire];
}

/// `GESTURE` (client → hôte) : je fais un geste.
final class GesturePayload {
  /// Crée le contenu.
  const GesturePayload({required this.gesture});

  /// Lit le contenu.
  factory GesturePayload.fromJson(JsonMap json) => GesturePayload(
    gesture: TableGesture.fromWire(json.reqString('gesture', maxLength: 16)),
  );

  /// Geste, ou `null` s'il est inconnu de cette version.
  final TableGesture? gesture;

  /// Représentation JSON.
  JsonMap toJson() => {'gesture': gesture?.name ?? ''};
}

/// `GESTURED` (hôte → tous) : le joueur du siège [seat] fait un geste.
final class GesturedPayload {
  /// Crée le contenu.
  const GesturedPayload({required this.seat, required this.gesture});

  /// Lit le contenu.
  factory GesturedPayload.fromJson(JsonMap json) => GesturedPayload(
    seat: json.reqInt('seat', min: 0, max: 7),
    gesture: TableGesture.fromWire(json.reqString('gesture', maxLength: 16)),
  );

  /// Siège du joueur.
  final int seat;

  /// Geste, ou `null` s'il est inconnu de cette version.
  final TableGesture? gesture;

  /// Représentation JSON.
  JsonMap toJson() => {'seat': seat, 'gesture': gesture?.name ?? ''};
}

/// Dernier geste d'un siège. Le numéro distingue deux gestes identiques.
typedef SeatGesture = ({TableGesture gesture, int serial});

/// `SHOW_HAND` (client → hôte) : le joueur montre ses cartes après la main.
final class ShowHandPayload {
  /// Crée le contenu.
  const ShowHandPayload({required this.handNumber});

  /// Lit le contenu.
  factory ShowHandPayload.fromJson(JsonMap json) =>
      ShowHandPayload(handNumber: json.reqInt('handNumber', min: 1));

  /// Main concernée.
  final int handNumber;

  /// Représentation JSON.
  JsonMap toJson() => {'handNumber': handNumber};
}
