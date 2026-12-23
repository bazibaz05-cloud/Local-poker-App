import 'dart:math';

import '../cards/card.dart';
import '../cards/deck.dart';
import '../config/blind_structure.dart';
import '../evaluator/hand_evaluator.dart';
import '../evaluator/hand_rank.dart';
import 'actions.dart';
import 'events.dart';
import 'pots.dart';
import 'rule_violation.dart';

/// Joueur qui entre dans une main : son siège, son identifiant et son tapis.
final class HandEntrant {
  /// Crée un participant.
  const HandEntrant({
    required this.seat,
    required this.playerId,
    required this.stack,
  });

  /// Siège autour de la table (0 à `seatCount - 1`).
  final int seat;

  /// Identifiant du joueur.
  final String playerId;

  /// Tapis au début de la main (strictement positif).
  final int stack;
}

/// État d'un joueur pendant une main (lecture seule).
abstract interface class HandPlayer {
  /// Siège.
  int get seat;

  /// Identifiant du joueur.
  String get playerId;

  /// Tapis au début de la main.
  int get startingStack;

  /// Jetons restants devant le joueur (hors mises).
  int get stack;

  /// Total misé sur le tour d'enchères en cours.
  int get committedStreet;

  /// Total misé depuis le début de la main (blinds comprises).
  int get committedTotal;

  /// Cartes privées (vide avant la distribution).
  List<Card> get holeCards;

  /// Vrai si le joueur s'est couché.
  bool get hasFolded;

  /// Vrai si le joueur est encore en lice et n'a plus de jetons.
  bool get isAllIn;

  /// Vrai si le joueur a déjà agi volontairement sur ce tour.
  bool get hasActedThisStreet;
}

/// Phase d'une main.
enum HandPhase {
  /// Créée, pas encore commencée ([HandEngine.start]).
  notStarted,

  /// Un joueur doit agir ([HandEngine.toActSeat]).
  betting,

  /// Le tour d'enchères est clos : l'hôte doit appeler [HandEngine.advance]
  /// (après une courte pause de mise en scène) pour retourner les cartes
  /// suivantes ou passer à l'abattage.
  waitingAdvance,

  /// Main terminée, pots distribués.
  complete,
}

/// Machine à états d'une main de Texas Hold'em No-Limit.
///
/// Le moteur est déterministe : il ne mesure pas le temps et ne tire aucune
/// carte au hasard lui-même (il reçoit un [Deck] déjà mélangé). Chaque
/// méthode qui modifie l'état renvoie la liste des [GameEvent] produits.
///
/// Déroulé : [start] (blinds, distribution), puis une suite de [act] ou
/// [timeout] tant que la phase est [HandPhase.betting], entrecoupée
/// d'[advance] quand la phase est [HandPhase.waitingAdvance], jusqu'à
/// [HandPhase.complete].
///
/// Règles appliquées :
/// - mise minimale d'une grosse blind ; relance minimale égale à la dernière
///   relance complète ; les montants sont des totaux (« relance à ») ;
/// - un all-in inférieur à une relance complète ne rouvre pas les enchères :
///   un joueur qui a déjà parlé ne peut relancer que si la mise a augmenté
///   d'au moins une relance complète depuis sa dernière action (règle TDA,
///   qui couvre aussi les all-ins courts successifs) ;
/// - une grosse blind trop courte est payée all-in, mais les autres doivent
///   suivre la grosse blind complète ;
/// - la grosse blind garde son option préflop ;
/// - une mise non suivie est rendue avant le ramassage ;
/// - plus de relance possible quand aucun adversaire ne peut répondre ;
/// - quand au plus un joueur peut encore miser, les mains sont montrées et
///   les cartes communes restantes sont retournées sans enchères.
final class HandEngine {
  /// Prépare une main. Les sièges des participants doivent être distincts et
  /// compris entre 0 et [seatCount] - 1.
  HandEngine({
    required this.handNumber,
    required List<HandEntrant> entrants,
    required this.seatCount,
    required this.buttonSeat,
    required this.smallBlindSeat,
    required this.bigBlindSeat,
    required this.blinds,
    required this.chipUnit,
    required this._deck,
  }) : _lastFullRaise = blinds.bigBlind {
    if (entrants.length < 2) {
      throw ArgumentError('Une main demande au moins deux joueurs.');
    }
    if (chipUnit <= 0) throw ArgumentError.value(chipUnit, 'chipUnit');
    for (final e in entrants) {
      if (e.seat < 0 || e.seat >= seatCount) {
        throw ArgumentError('Siège hors de la table : ${e.seat}');
      }
      if (e.stack <= 0) {
        throw ArgumentError('Le joueur du siège ${e.seat} n\'a pas de jetons.');
      }
      if (_bySeat.containsKey(e.seat)) {
        throw ArgumentError('Siège en double : ${e.seat}');
      }
      final seat = _Seat(e.seat, e.playerId, e.stack);
      _bySeat[e.seat] = seat;
      _players.add(seat);
    }
    _players.sort((a, b) => a.seat - b.seat);
    if (buttonSeat < 0 || buttonSeat >= seatCount) {
      throw ArgumentError('Bouton hors de la table : $buttonSeat');
    }
    if (!_bySeat.containsKey(bigBlindSeat)) {
      throw ArgumentError('La grosse blind doit être un participant.');
    }
    final sb = smallBlindSeat;
    if (sb != null && (!_bySeat.containsKey(sb) || sb == bigBlindSeat)) {
      throw ArgumentError('Petite blind invalide : $sb');
    }
  }

  /// Numéro de la main.
  final int handNumber;

  /// Nombre de places autour de la table (pour le sens de rotation).
  final int seatCount;

  /// Siège du bouton (peut être vide : bouton mort).
  final int buttonSeat;

  /// Siège qui paie la petite blind, ou `null` (petite blind morte).
  final int? smallBlindSeat;

  /// Siège qui paie la grosse blind.
  final int bigBlindSeat;

  /// Blinds de la main.
  final BlindLevel blinds;

  /// Unité de jeton : mises et parts de pot en sont des multiples.
  final int chipUnit;

  final Deck _deck;
  final List<_Seat> _players = [];
  final Map<int, _Seat> _bySeat = {};
  final List<Card> _board = [];
  Street _street = Street.preflop;
  HandPhase _phase = HandPhase.notStarted;
  int _currentBet = 0;
  int _lastFullRaise;
  int? _toAct;
  bool _revealed = false;
  bool _wentToShowdown = false;

  // ---------------------------------------------------------------------------
  // Lecture de l'état
  // ---------------------------------------------------------------------------

  /// Phase de la main.
  HandPhase get phase => _phase;

  /// Tour d'enchères en cours (ou dernier tour joué).
  Street get street => _street;

  /// Cartes communes retournées.
  List<Card> get board => List.unmodifiable(_board);

  /// Siège qui doit agir, ou `null`.
  int? get toActSeat => _phase == HandPhase.betting ? _toAct : null;

  /// Mise la plus haute à suivre sur ce tour.
  int get currentBet => _currentBet;

  /// Taille de la dernière relance complète (relance minimale).
  int get lastFullRaise => _lastFullRaise;

  /// Participants, triés par siège.
  List<HandPlayer> get players => List.unmodifiable(_players);

  /// Participant du siège [seat], ou `null`.
  HandPlayer? player(int seat) => _bySeat[seat];

  /// Vrai si les mains en lice ont été montrées.
  bool get isRevealed => _revealed;

  /// Sièges dont les cartes ont été montrées.
  Set<int> get revealedSeats => _revealed
      ? {
          for (final p in _players)
            if (!p.folded) p.seat,
        }
      : const {};

  /// Vrai si la main s'est terminée par un abattage.
  bool get wentToShowdown => _wentToShowdown;

  /// Total en jeu dans la main (pots + mises du tour). 0 une fois la main
  /// terminée.
  int get potTotal => _phase == HandPhase.complete
      ? 0
      : _players.fold(0, (sum, p) => sum + p.committedTotal);

  /// Pots déjà constitués (mises des tours précédents), sans les mises du
  /// tour en cours. Vide une fois la main terminée.
  List<Pot> get collectedPots {
    if (_phase == HandPhase.complete) return const [];
    return PotCalculator.computePots([
      for (final p in _players)
        PotContribution(
          seat: p.seat,
          amount: p.committedTotal - p.committedStreet,
          folded: p.folded,
        ),
    ]);
  }

  /// Total des jetons de la main (tapis + mises) : constant du début à la fin.
  int get chipsInPlay => _players.fold(0, (sum, p) => sum + p.stack) + potTotal;

  // ---------------------------------------------------------------------------
  // Déroulement
  // ---------------------------------------------------------------------------

  /// Démarre la main : blinds, puis distribution de deux cartes à chacun,
  /// une par une en partant de la gauche du bouton.
  List<GameEvent> start() {
    if (_phase != HandPhase.notStarted) {
      throw StateError('La main a déjà commencé.');
    }
    final events = <GameEvent>[
      HandStarted(
        handNumber: handNumber,
        buttonSeat: buttonSeat,
        smallBlindSeat: smallBlindSeat,
        bigBlindSeat: bigBlindSeat,
        blinds: blinds,
        seats: [for (final p in _players) p.seat],
      ),
    ];
    final sb = smallBlindSeat;
    if (sb != null) {
      _postBlind(_bySeat[sb]!, blinds.smallBlind, BlindType.small, events);
    }
    _postBlind(_bySeat[bigBlindSeat]!, blinds.bigBlind, BlindType.big, events);
    // Même si la grosse blind est trop courte, il faut suivre la blind complète.
    _currentBet = blinds.bigBlind;
    _lastFullRaise = blinds.bigBlind;

    final order = _clockwiseFrom(buttonSeat);
    for (var round = 0; round < 2; round++) {
      for (final p in order) {
        p.hole.add(_deck.draw());
      }
    }
    events.add(HoleCardsDealt([for (final p in order) p.seat]));

    _phase = HandPhase.betting;
    _toAct = _nextToActAfter(bigBlindSeat);
    if (_toAct == null) _closeBettingRound(events);
    return events;
  }

  /// Actions légales du siège [seat], ou `null` si ce n'est pas à lui d'agir.
  LegalActions? legalActionsFor(int seat) {
    if (_phase != HandPhase.betting || _toAct != seat) return null;
    final p = _bySeat[seat]!;
    final toCall = max(0, _currentBet - p.committedStreet);
    final callAmount = min(toCall, p.stack);
    final maxTo = p.committedStreet + p.stack;
    final othersCanAct = _players.any((o) => !identical(o, p) && o.canAct);
    final reopened =
        !p.acted || _currentBet - p.levelAtLastAction >= _lastFullRaise;
    final raiseAllowed = othersCanAct && reopened && maxTo > _currentBet;
    final fullMinTo = _currentBet == 0
        ? blinds.bigBlind
        : _currentBet + _lastFullRaise;
    final minTo = min(fullMinTo, maxTo);
    return LegalActions(
      seat: seat,
      canCheck: toCall == 0,
      callAmount: callAmount,
      canBet: raiseAllowed && _currentBet == 0,
      canRaise: raiseAllowed && _currentBet > 0,
      minRaiseTo: raiseAllowed ? minTo : 0,
      maxRaiseTo: raiseAllowed ? maxTo : 0,
      canAllIn: raiseAllowed || (toCall > 0 && p.stack <= toCall),
      allInTo: maxTo,
      currentBet: _currentBet,
      committed: p.committedStreet,
      stack: p.stack,
      potTotal: potTotal,
      chipUnit: chipUnit,
    );
  }

  /// Vérifie une action sans rien modifier : renvoie la règle enfreinte, ou
  /// `null` si l'action est valide.
  RuleViolation? validate(int seat, PlayerAction action) {
    if (_phase != HandPhase.betting || _toAct == null) {
      return RuleViolation.handNotBetting;
    }
    if (!_bySeat.containsKey(seat)) return RuleViolation.unknownSeat;
    if (seat != _toAct) return RuleViolation.notYourTurn;
    final legal = legalActionsFor(seat)!;
    switch (action.kind) {
      case ActionKind.fold:
        return null;
      case ActionKind.check:
        return legal.canCheck ? null : RuleViolation.cannotCheck;
      case ActionKind.call:
        return legal.callAmount > 0 ? null : RuleViolation.nothingToCall;
      case ActionKind.bet:
        if (_currentBet > 0) return RuleViolation.useRaise;
        if (!legal.canBet) return RuleViolation.raiseNotAllowed;
        return _checkAmount(action.amount, legal);
      case ActionKind.raise:
        if (_currentBet == 0) return RuleViolation.useBet;
        if (!legal.canRaise) return RuleViolation.raiseNotAllowed;
        return _checkAmount(action.amount, legal);
      case ActionKind.allIn:
        return legal.canAllIn ? null : RuleViolation.raiseNotAllowed;
    }
  }

  /// Applique l'action du joueur [seat]. Lève une [PokerRuleException] si
  /// l'action est invalide (l'état n'est alors pas modifié).
  List<GameEvent> act(int seat, PlayerAction action) =>
      _apply(seat, action, automatic: false);

  /// Temps écoulé pour le joueur [seat] : parole si c'est possible, sinon il
  /// se couche.
  ///
  /// Avec [fold], il se couche même s'il pouvait parler (joueur exclu).
  List<GameEvent> timeout(int seat, {bool fold = false}) {
    final legal = legalActionsFor(seat);
    if (legal == null) {
      throw PokerRuleException(
        validate(seat, const PlayerAction.fold()) ??
            RuleViolation.handNotBetting,
      );
    }
    return _apply(
      seat,
      legal.canCheck && !fold
          ? const PlayerAction.check()
          : const PlayerAction.fold(),
      automatic: true,
    );
  }

  /// Étape automatique : retourne les cartes communes suivantes (et ouvre le
  /// tour d'enchères s'il reste au moins deux joueurs capables de miser), ou
  /// procède à l'abattage si la river est terminée.
  List<GameEvent> advance() {
    if (_phase != HandPhase.waitingAdvance) {
      throw StateError('Aucune étape automatique en attente.');
    }
    final events = <GameEvent>[];
    if (_street == Street.river) {
      _showdown(events);
      return events;
    }
    _street = Street.values[_street.index + 1];
    final cards = _deck.drawMany(_street == Street.flop ? 3 : 1);
    _board.addAll(cards);
    events.add(
      BoardDealt(
        street: _street,
        cards: List.unmodifiable(cards),
        board: List.unmodifiable(_board),
      ),
    );
    if (_players.where((p) => p.canAct).length >= 2) {
      _phase = HandPhase.betting;
      _toAct = _nextToActAfter(buttonSeat);
      if (_toAct == null) _closeBettingRound(events);
    }
    // Sinon on reste en attente : tapis, les cartes suivantes arrivent sans
    // enchères.
    return events;
  }

  // ---------------------------------------------------------------------------
  // Mécanique interne
  // ---------------------------------------------------------------------------

  List<GameEvent> _apply(
    int seat,
    PlayerAction action, {
    required bool automatic,
  }) {
    final violation = validate(seat, action);
    if (violation != null) throw PokerRuleException(violation);
    final p = _bySeat[seat]!;
    final events = <GameEvent>[];
    switch (action.kind) {
      case ActionKind.fold:
        p.folded = true;
        p.acted = true;
        events.add(
          PlayerActed(
            seat: seat,
            kind: ActionKind.fold,
            amountAdded: 0,
            committedStreet: p.committedStreet,
            isAllIn: false,
            automatic: automatic,
          ),
        );
      case ActionKind.check:
        p.acted = true;
        p.levelAtLastAction = _currentBet;
        events.add(
          PlayerActed(
            seat: seat,
            kind: ActionKind.check,
            amountAdded: 0,
            committedStreet: p.committedStreet,
            isAllIn: false,
            automatic: automatic,
          ),
        );
      case ActionKind.call:
        _call(p, events, automatic);
      case ActionKind.bet || ActionKind.raise:
        _raiseTo(p, action.amount!, action.kind, events, automatic);
      case ActionKind.allIn:
        final maxTo = p.committedStreet + p.stack;
        if (maxTo <= _currentBet) {
          _call(p, events, automatic);
        } else {
          _raiseTo(
            p,
            maxTo,
            _currentBet == 0 ? ActionKind.bet : ActionKind.raise,
            events,
            automatic,
          );
        }
    }
    _afterAction(seat, events);
    return events;
  }

  RuleViolation? _checkAmount(int? amount, LegalActions legal) {
    if (amount == null) return RuleViolation.amountMissing;
    if (amount > legal.maxRaiseTo) return RuleViolation.amountTooLarge;
    // Le tapis est toujours accepté, même sous le minimum (all-in incomplet).
    if (amount == legal.maxRaiseTo) return null;
    if (amount < legal.minRaiseTo) return RuleViolation.amountTooSmall;
    if (amount % chipUnit != 0) return RuleViolation.amountNotMultipleOfUnit;
    return null;
  }

  void _postBlind(_Seat p, int amount, BlindType type, List<GameEvent> events) {
    final paid = min(amount, p.stack);
    _commit(p, paid);
    events.add(
      BlindPosted(
        seat: p.seat,
        type: type,
        amount: paid,
        isAllIn: p.stack == 0,
      ),
    );
  }

  void _commit(_Seat p, int amount) {
    p.stack -= amount;
    p.committedStreet += amount;
    p.committedTotal += amount;
  }

  void _call(_Seat p, List<GameEvent> events, bool automatic) {
    final amount = min(_currentBet - p.committedStreet, p.stack);
    _commit(p, amount);
    p.acted = true;
    p.levelAtLastAction = _currentBet;
    events.add(
      PlayerActed(
        seat: p.seat,
        kind: ActionKind.call,
        amountAdded: amount,
        committedStreet: p.committedStreet,
        isAllIn: p.stack == 0,
        automatic: automatic,
      ),
    );
  }

  void _raiseTo(
    _Seat p,
    int to,
    ActionKind kind,
    List<GameEvent> events,
    bool automatic,
  ) {
    final increment = to - _currentBet;
    final added = to - p.committedStreet;
    _commit(p, added);
    // Seule une relance complète change la relance minimale et rouvre les
    // enchères pour ceux qui ont déjà parlé.
    if (increment >= _lastFullRaise) _lastFullRaise = increment;
    _currentBet = to;
    p.acted = true;
    p.levelAtLastAction = to;
    events.add(
      PlayerActed(
        seat: p.seat,
        kind: kind,
        amountAdded: added,
        committedStreet: to,
        isAllIn: p.stack == 0,
        automatic: automatic,
      ),
    );
  }

  void _afterAction(int lastSeat, List<GameEvent> events) {
    final inHand = _players.where((p) => !p.folded).toList();
    if (inHand.length == 1) {
      _winWithoutShowdown(inHand.single, events);
      return;
    }
    _toAct = _nextToActAfter(lastSeat);
    if (_toAct == null) _closeBettingRound(events);
  }

  /// Vrai si [p] doit encore agir sur ce tour.
  bool _needsToAct(_Seat p) {
    if (!p.canAct) return false;
    var othersCanAct = false;
    var maxOther = 0;
    for (final o in _players) {
      if (identical(o, p) || o.folded) continue;
      if (o.stack > 0) othersCanAct = true;
      if (o.committedStreet > maxOther) maxOther = o.committedStreet;
    }
    // Seul joueur à pouvoir miser : il n'agit que s'il doit suivre une mise.
    if (!othersCanAct) return p.committedStreet < maxOther;
    return !p.acted || p.committedStreet < _currentBet;
  }

  int? _nextToActAfter(int seat) {
    for (final p in _clockwiseFrom(seat)) {
      if (_needsToAct(p)) return p.seat;
    }
    return null;
  }

  List<_Seat> _clockwiseFrom(int seat) => [
    for (final s in clockwiseFrom(seat, _bySeat.keys, seatCount)) _bySeat[s]!,
  ];

  void _closeBettingRound(List<GameEvent> events) {
    _returnUncalledBet(events);
    _collect(events);
    _toAct = null;
    final ableCount = _players.where((p) => p.canAct).length;
    if (_street != Street.river && ableCount <= 1 && !_revealed) {
      _reveal(events);
    }
    _phase = HandPhase.waitingAdvance;
  }

  /// Rend au plus gros miseur la part de sa mise que personne n'a suivie.
  void _returnUncalledBet(List<GameEvent> events) {
    _Seat? top;
    var topAmount = -1;
    var second = 0;
    for (final p in _players) {
      final c = p.committedStreet;
      if (c > topAmount) {
        second = max(second, topAmount);
        topAmount = c;
        top = p;
      } else if (c > second) {
        second = c;
      }
    }
    if (top != null && !top.folded && topAmount > second) {
      final diff = topAmount - second;
      top.stack += diff;
      top.committedStreet -= diff;
      top.committedTotal -= diff;
      events.add(UncalledBetReturned(seat: top.seat, amount: diff));
    }
  }

  void _collect(List<GameEvent> events) {
    final collected = _players.fold(0, (sum, p) => sum + p.committedStreet);
    for (final p in _players) {
      p.committedStreet = 0;
      p.acted = false;
      p.levelAtLastAction = 0;
    }
    _currentBet = 0;
    _lastFullRaise = blinds.bigBlind;
    events.add(
      BetsCollected(
        street: _street,
        collected: collected,
        pots: _computePots(),
      ),
    );
  }

  void _reveal(List<GameEvent> events) {
    _revealed = true;
    events.add(
      CardsRevealed([
        for (final p in _clockwiseFrom(buttonSeat))
          if (!p.folded) RevealedHand(seat: p.seat, cards: p.holeCards),
      ]),
    );
  }

  List<Pot> _computePots() => PotCalculator.computePots([
    for (final p in _players)
      PotContribution(seat: p.seat, amount: p.committedTotal, folded: p.folded),
  ]);

  void _winWithoutShowdown(_Seat winner, List<GameEvent> events) {
    _returnUncalledBet(events);
    _collect(events);
    _toAct = null;
    final pots = _computePots();
    for (var i = pots.length - 1; i >= 0; i--) {
      winner.stack += pots[i].amount;
      events.add(
        PotAwarded(
          potIndex: i,
          amount: pots[i].amount,
          shares: [PotShare(winner.seat, pots[i].amount)],
          winningRank: null,
        ),
      );
    }
    _finish(events, showdown: false);
  }

  void _showdown(List<GameEvent> events) {
    if (!_revealed) _reveal(events);
    final contenders = _clockwiseFrom(buttonSeat)
        .where((p) => !p.folded)
        .toList();
    final ranks = <int, HandRank>{
      for (final p in contenders)
        p.seat: HandEvaluator.evaluate([...p.hole, ..._board]),
    };
    events.add(
      ShowdownEvaluated([
        for (final p in contenders)
          ShowdownResult(seat: p.seat, rank: ranks[p.seat]!),
      ]),
    );
    // Ordre des sièges à partir de la gauche du bouton : sert à attribuer
    // les jetons indivisibles.
    final order = [for (final p in contenders) p.seat];
    final pots = _computePots();
    // Les pots secondaires d'abord (le dernier créé en premier), le pot
    // principal en dernier.
    for (var i = pots.length - 1; i >= 0; i--) {
      final pot = pots[i];
      final eligible = order.where(pot.eligibleSeats.contains).toList();
      final best = eligible.map((s) => ranks[s]!.value).reduce(max);
      final winners = eligible.where((s) => ranks[s]!.value == best).toList();
      final shares = PotCalculator.split(
        amount: pot.amount,
        winnersInOrder: winners,
        unit: chipUnit,
      );
      for (final share in shares) {
        _bySeat[share.seat]!.stack += share.amount;
      }
      events.add(
        PotAwarded(
          potIndex: i,
          amount: pot.amount,
          shares: shares,
          winningRank: ranks[winners.first],
        ),
      );
    }
    _finish(events, showdown: true);
  }

  void _finish(List<GameEvent> events, {required bool showdown}) {
    _phase = HandPhase.complete;
    _wentToShowdown = showdown;
    _toAct = null;
    events.add(
      HandEnded(
        handNumber: handNumber,
        stacks: {for (final p in _players) p.seat: p.stack},
        wentToShowdown: showdown,
      ),
    );
  }
}

/// État modifiable d'un participant (interne au moteur).
final class _Seat implements HandPlayer {
  _Seat(this.seat, this.playerId, this.startingStack) : stack = startingStack;

  @override
  final int seat;

  @override
  final String playerId;

  @override
  final int startingStack;

  @override
  int stack;

  @override
  int committedStreet = 0;

  @override
  int committedTotal = 0;

  /// Cartes privées (modifiables par le moteur).
  final List<Card> hole = [];

  /// Vrai si le joueur s'est couché.
  bool folded = false;

  /// Vrai si le joueur a agi volontairement sur ce tour.
  bool acted = false;

  /// Mise à suivre juste après la dernière action du joueur sur ce tour :
  /// sert à savoir si les enchères ont été rouvertes pour lui.
  int levelAtLastAction = 0;

  /// Peut encore miser (en lice et avec des jetons).
  bool get canAct => !folded && stack > 0;

  @override
  List<Card> get holeCards => List.unmodifiable(hole);

  @override
  bool get hasFolded => folded;

  @override
  bool get isAllIn => !folded && stack == 0;

  @override
  bool get hasActedThisStreet => acted;
}
