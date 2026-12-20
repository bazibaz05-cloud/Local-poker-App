import 'dart:math';

import '../cards/card.dart';
import '../cards/deck.dart';
import '../config/blind_structure.dart';
import '../config/table_config.dart';
import 'actions.dart';
import 'events.dart';
import 'hand_engine.dart';
import 'positions.dart';
import 'rule_violation.dart';

/// Joueur assis à la table au début de la partie.
final class SeatedPlayer {
  /// Crée un joueur assis.
  const SeatedPlayer({required this.id, required this.stack});

  /// Identifiant unique du joueur.
  final String id;

  /// Tapis de départ.
  final int stack;
}

/// État d'un joueur sur l'ensemble de la partie (lecture seule).
abstract interface class GamePlayer {
  /// Identifiant du joueur.
  String get id;

  /// Siège (fixe pour toute la partie).
  int get seat;

  /// Tapis entre deux mains (pendant une main, voir [HandEngine.player]).
  int get stack;

  /// Vrai si le joueur n'a plus de jetons.
  bool get isEliminated;

  /// Place finale (1 pour le vainqueur), ou `null` si le joueur est encore en
  /// jeu.
  int? get finishPlace;
}

/// Fabrique le paquet de chaque main (permet aux tests d'imposer les cartes).
typedef DeckFactory = Deck Function(int handNumber);

/// Une partie complète : suite de mains, bouton, blinds, éliminations.
///
/// Format tournoi : tapis de départ fixe, pas de recave, pas d'arrivée en
/// cours de partie. La partie se termine quand un seul joueur a encore des
/// jetons. Le temps (minuteurs, niveaux) est géré par l'hôte, qui appelle
/// [scheduleLevel] et [timeout] au bon moment.
final class Game {
  /// Crée une partie avec un placement des joueurs et un bouton tirés au sort
  /// (par défaut avec `Random.secure()`).
  factory Game.create({
    required TableConfig config,
    required List<String> playerIds,
    Random? random,
    DeckFactory? deckFactory,
  }) {
    final rng = random ?? Random.secure();
    final ids = playerIds.toList();
    fisherYatesShuffle(ids, rng);
    return Game(
      config: config,
      seats: [
        for (final id in ids) SeatedPlayer(id: id, stack: config.startingStack),
      ],
      firstButtonSeat: ids.isEmpty ? 0 : rng.nextInt(ids.length),
      random: rng,
      deckFactory: deckFactory,
    );
  }

  /// Crée une partie avec un placement imposé : le joueur d'index `i` de
  /// [seats] est assis au siège `i`.
  Game({
    required this.config,
    required List<SeatedPlayer> seats,
    required int firstButtonSeat,
    Random? random,
    DeckFactory? deckFactory,
  }) : _firstButton = firstButtonSeat,
       _random = random ?? Random.secure() {
    if (seats.length < TableConfig.minPlayers ||
        seats.length > TableConfig.maxSeats) {
      throw ArgumentError(
        'Une partie se joue de ${TableConfig.minPlayers} à '
        '${TableConfig.maxSeats} joueurs.',
      );
    }
    if (seats.map((s) => s.id).toSet().length != seats.length) {
      throw ArgumentError('Deux joueurs ont le même identifiant.');
    }
    if (seats.any((s) => s.stack <= 0)) {
      throw ArgumentError('Chaque joueur doit commencer avec des jetons.');
    }
    if (firstButtonSeat < 0 || firstButtonSeat >= seats.length) {
      throw ArgumentError('Bouton initial invalide : $firstButtonSeat');
    }
    for (var i = 0; i < seats.length; i++) {
      _players.add(_Player(seats[i].id, i, seats[i].stack));
    }
    _deckFactory = deckFactory ?? (_) => Deck.shuffled(_random);
    _totalChips = seats.fold(0, (sum, s) => sum + s.stack);
  }

  /// Configuration de la table.
  final TableConfig config;

  final List<_Player> _players = [];
  final int _firstButton;
  final Random _random;
  late final DeckFactory _deckFactory;
  late final int _totalChips;
  BlindPositions? _lastPositions;
  int _handNumber = 0;
  int _levelIndex = 0;
  int _pendingLevel = 0;
  HandEngine? _hand;
  bool _handSettled = true;
  bool _over = false;

  // ---------------------------------------------------------------------------
  // Lecture de l'état
  // ---------------------------------------------------------------------------

  /// Joueurs, par siège.
  List<GamePlayer> get players => List.unmodifiable(_players);

  /// Nombre de sièges (joueurs au début de la partie).
  int get seatCount => _players.length;

  /// Joueur d'identifiant [id], ou `null`.
  GamePlayer? playerById(String id) {
    for (final p in _players) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Siège du joueur [id], ou `null`.
  int? seatOf(String id) => playerById(id)?.seat;

  /// Numéro de la dernière main commencée (0 avant la première).
  int get handNumber => _handNumber;

  /// Main en cours, ou dernière main jouée (pour afficher son résultat).
  HandEngine? get hand => _hand;

  /// Vrai si une main est commencée et pas encore terminée.
  bool get isHandInProgress =>
      _hand != null && _hand!.phase != HandPhase.complete;

  /// Vrai si la partie est terminée.
  bool get isOver => _over;

  /// Nombre de joueurs qui ont encore des jetons.
  int get activePlayerCount => _players.where((p) => !p.eliminated).length;

  /// Index du niveau de blinds en cours.
  int get levelIndex => _levelIndex;

  /// Index du niveau qui s'appliquera à la prochaine main.
  int get pendingLevelIndex => _pendingLevel;

  /// Blinds en cours.
  BlindLevel get currentBlinds => config.blindStructure.levelAt(_levelIndex);

  /// Blinds du niveau suivant, ou `null` s'il n'y en a pas.
  BlindLevel? get nextBlinds => _levelIndex < config.blindStructure.lastIndex
      ? config.blindStructure.levelAt(_levelIndex + 1)
      : null;

  /// Total des jetons de la table au début de la partie.
  int get totalChips => _totalChips;

  /// Total des jetons comptés maintenant (tapis + mises) : doit toujours être
  /// égal à [totalChips].
  int get chipsCounted {
    final hand = _hand;
    if (hand == null || hand.phase == HandPhase.complete) {
      return _players.fold(0, (sum, p) => sum + p.stack);
    }
    var outside = 0;
    for (final p in _players) {
      if (hand.player(p.seat) == null) outside += p.stack;
    }
    return hand.chipsInPlay + outside;
  }

  /// Classement : joueurs encore en jeu (du plus gros tapis au plus petit),
  /// puis joueurs éliminés par place.
  List<Standing> get standings {
    final hand = _hand;
    // Pendant une main, les mises du joueur comptent encore dans son tapis.
    int liveStack(_Player p) {
      final hp = hand?.player(p.seat);
      if (hp == null || hand!.phase == HandPhase.complete) return p.stack;
      return hp.stack + hp.committedTotal;
    }

    final alive = _players.where((p) => !p.eliminated).toList()
      ..sort((a, b) => liveStack(b) - liveStack(a));
    final out = _players.where((p) => p.eliminated).toList()
      ..sort((a, b) => a.finishPlace! - b.finishPlace!);
    return [
      for (final p in alive)
        Standing(
          playerId: p.id,
          seat: p.seat,
          stack: liveStack(p),
          place: p.finishPlace,
        ),
      for (final p in out)
        Standing(playerId: p.id, seat: p.seat, stack: 0, place: p.finishPlace),
    ];
  }

  /// Cartes privées du joueur [playerId] dans la main en cours (vide s'il ne
  /// participe pas). À n'envoyer qu'à ce joueur.
  List<Card> holeCardsOf(String playerId) {
    final seat = seatOf(playerId);
    if (seat == null) return const [];
    return _hand?.player(seat)?.holeCards ?? const [];
  }

  /// Actions légales du siège [seat], ou `null` si ce n'est pas à lui d'agir.
  LegalActions? legalActionsFor(int seat) => _hand?.legalActionsFor(seat);

  /// Vérifie une action sans la jouer (voir [HandEngine.validate]).
  RuleViolation? validate(int seat, PlayerAction action) {
    final hand = _hand;
    return hand == null
        ? RuleViolation.handNotBetting
        : hand.validate(seat, action);
  }

  // ---------------------------------------------------------------------------
  // Commandes
  // ---------------------------------------------------------------------------

  /// Programme le niveau de blinds [index] pour la prochaine main (borné à la
  /// structure). Une main en cours n'est pas modifiée.
  void scheduleLevel(int index) {
    _pendingLevel = index.clamp(0, config.blindStructure.lastIndex);
  }

  /// Programme le niveau suivant pour la prochaine main.
  void scheduleNextLevel() => scheduleLevel(_pendingLevel + 1);

  /// Commence la main suivante.
  List<GameEvent> startHand() {
    if (_over) throw StateError('La partie est terminée.');
    if (isHandInProgress) throw StateError('Une main est déjà en cours.');
    final events = <GameEvent>[];
    if (_pendingLevel != _levelIndex) {
      _levelIndex = _pendingLevel;
      events.add(LevelChanged(levelIndex: _levelIndex, blinds: currentBlinds));
    }
    final active = [for (final p in _players) !p.eliminated];
    final previous = _lastPositions;
    final positions = previous == null
        ? PositionRules.firstHand(button: _firstButton, active: active)
        : PositionRules.nextHand(previous: previous, active: active);
    _lastPositions = positions;
    _handNumber++;
    final hand = HandEngine(
      handNumber: _handNumber,
      entrants: [
        for (final p in _players)
          if (!p.eliminated)
            HandEntrant(seat: p.seat, playerId: p.id, stack: p.stack),
      ],
      seatCount: _players.length,
      buttonSeat: positions.button,
      smallBlindSeat: positions.smallBlind,
      bigBlindSeat: positions.bigBlind,
      blinds: currentBlinds,
      chipUnit: config.chipUnit,
      deck: _deckFactory(_handNumber),
    );
    _hand = hand;
    _handSettled = false;
    events.addAll(hand.start());
    _settleIfComplete(events);
    return events;
  }

  /// Joue l'action du siège [seat] (voir [HandEngine.act]).
  List<GameEvent> act(int seat, PlayerAction action) {
    final events = [..._requireHand().act(seat, action)];
    _settleIfComplete(events);
    return events;
  }

  /// Temps écoulé pour le siège [seat] (voir [HandEngine.timeout]).
  List<GameEvent> timeout(int seat) {
    final events = [..._requireHand().timeout(seat)];
    _settleIfComplete(events);
    return events;
  }

  /// Étape automatique de la main (voir [HandEngine.advance]).
  List<GameEvent> advance() {
    final hand = _hand;
    if (hand == null) throw StateError('Aucune main en cours.');
    final events = [...hand.advance()];
    _settleIfComplete(events);
    return events;
  }

  HandEngine _requireHand() {
    final hand = _hand;
    if (hand == null) throw PokerRuleException(RuleViolation.handNotBetting);
    return hand;
  }

  /// Reporte les tapis de la main terminée, élimine les joueurs sans jetons
  /// et détecte la fin de partie.
  void _settleIfComplete(List<GameEvent> events) {
    final hand = _hand;
    if (hand == null || hand.phase != HandPhase.complete || _handSettled) {
      return;
    }
    _handSettled = true;
    final remainingBefore = activePlayerCount;
    final busted = <_Player>[];
    for (final hp in hand.players) {
      final player = _players[hp.seat];
      player.stack = hp.stack;
      if (hp.stack == 0) busted.add(player);
    }
    int startOf(_Player p) => hand.player(p.seat)!.startingStack;
    busted.sort((a, b) => startOf(b) - startOf(a));
    final remainingAfter = remainingBefore - busted.length;
    for (final p in busted) {
      // Éliminés sur la même main : le plus gros tapis de départ est mieux
      // classé ; à tapis égal, même place.
      final better = busted.where((o) => startOf(o) > startOf(p)).length;
      p.eliminated = true;
      p.finishPlace = remainingAfter + 1 + better;
      events.add(
        PlayerEliminated(seat: p.seat, playerId: p.id, place: p.finishPlace!),
      );
    }
    if (remainingAfter <= 1) {
      _over = true;
      for (final p in _players.where((p) => !p.eliminated)) {
        p.finishPlace = 1;
      }
      events.add(GameOver(standings));
    }
  }
}

/// État modifiable d'un joueur (interne).
final class _Player implements GamePlayer {
  _Player(this.id, this.seat, this.stack);

  @override
  final String id;

  @override
  final int seat;

  @override
  int stack;

  /// Vrai une fois le joueur éliminé.
  bool eliminated = false;

  @override
  int? finishPlace;

  @override
  bool get isEliminated => eliminated;
}
