import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../protocol/constants.dart';
import '../protocol/engine_wire.dart';
import '../protocol/error_code.dart';
import '../protocol/game_payloads.dart';
import '../protocol/ids.dart';
import '../protocol/message.dart';
import '../protocol/message_type.dart';
import '../protocol/player_style.dart';
import '../protocol/session_payloads.dart';
import '../protocol/table_event.dart';
import '../util/clock.dart';
import '../util/json_fields.dart';
import 'host_timings.dart';
import 'host_views.dart';

/// Connexion vue par l'hôte, une fois la poignée de main terminée.
///
/// Le serveur WebSocket en fournit une par client ; les tests utilisent une
/// implémentation en mémoire.
abstract interface class HostLink {
  /// Envoie un message (chiffré par le canal de la connexion).
  /// [payloadJson] est déjà encodé : il est partagé entre les destinataires.
  void send(MessageType type, String payloadJson);

  /// Ferme la connexion avec un code WebSocket et une raison.
  void close(int code, String reason);
}

/// Commande de l'hôte refusée (message en français pour l'interface).
final class HostCommandException implements Exception {
  /// Crée l'erreur.
  const HostCommandException(this.message);

  /// Message pour l'interface.
  final String message;

  @override
  String toString() => 'HostCommandException: $message';
}

/// Joueur éliminé qui demande une nouvelle chance.
typedef RebuyAsk = ({String id, String pseudo});

/// Observateur des messages sortants (audit de la simulation, journaux).
typedef OutgoingObserver = void Function(
  String playerId,
  MessageType type,
  String payloadJson,
);

/// Table hébergée : salon, partie, minuteurs, pause et vues par joueur.
///
/// Toute la logique est synchrone et pilotée par une [Clock] injectable.
/// Le transport appelle [attach], [handle] et [detach] ; l'interface de
/// l'hôte appelle directement [startGame], [pause], [resume], [kick]…
final class TableHost {
  /// Crée une table.
  TableHost({
    required this.tableId,
    required TableConfig config,
    required Clock clock,
    this.timings = const HostTimings(),
    Random? random,
    this._deckFactory,
    this.onOutgoing,
    this.onBroadcast,
    this.onLog,
  }) : _config = config,
       _clock = clock,
       _random = random ?? Random.secure() {
    final errors = config.validate();
    if (errors.isNotEmpty) throw ConfigError(errors.first);
    _actionTimer = _HostTimer(clock);
    _stepTimer = _HostTimer(clock);
    _levelTimer = _HostTimer(clock);
  }

  /// Identifiant de la table.
  final String tableId;

  /// Délais de l'hôte.
  final HostTimings timings;

  /// Observateur des messages sortants, s'il y en a un.
  final OutgoingObserver? onOutgoing;

  /// Observateur des diffusions (un appel par message diffusé à tous).
  final void Function(MessageType type, String payloadJson)? onBroadcast;

  /// Journal (débogage).
  final void Function(String message)? onLog;

  TableConfig _config;
  final Clock _clock;
  final Random _random;
  final DeckFactory? _deckFactory;

  final List<_Member> _members = [];
  final Map<HostLink, _Session> _sessions = {};
  final Map<String, String> _pseudoById = {};
  int _nextPlayerNumber = 1;
  String? _hostPlayerId;

  TablePhase _phase = TablePhase.lobby;
  Game? _game;
  int _gameNumber = 0;
  int _stateVersion = 0;
  bool _paused = false;
  int _pausedAt = 0;
  int _requestCounter = 0;
  _Request? _request;
  ({int requestId, String playerId})? _lastExpired;
  final List<TableEvent> _pendingEvents = [];
  int? _nextHandAt;

  /// Mains de l'abattage gardées cachées (les perdants qui n'ont rien
  /// choisi), et mains montrées par choix après la main.
  Set<int> _mucked = const {};
  final Set<int> _shownByChoice = {};
  bool _closed = false;

  late final _HostTimer _actionTimer;
  late final _HostTimer _stepTimer;
  late final _HostTimer _levelTimer;
  ScheduledTask? _sweepTask;

  TableStatePayload? _lastTableState;
  GameOverPayload? _lastGameOver;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<TableStatePayload> _states =
      StreamController<TableStatePayload>.broadcast();

  /// Demandes de nouvelle chance en attente de l'hôte.
  final Set<String> _rebuyAsks = {};

  // ---------------------------------------------------------------------------
  // Lecture (interface de l'hôte, tests)
  // ---------------------------------------------------------------------------

  /// Configuration de la table.
  TableConfig get config => _config;

  /// Phase de la table.
  TablePhase get phase => _phase;

  /// Partie en cours ou dernière partie terminée.
  Game? get game => _game;

  /// Vrai si la partie est en pause.
  bool get isPaused => _paused;

  /// Numéro de la dernière version d'état envoyée.
  int get stateVersion => _stateVersion;

  /// Dernier instantané public envoyé.
  TableStatePayload? get lastTableState => _lastTableState;

  /// Dernier classement de fin de partie.
  GameOverPayload? get lastGameOver => _lastGameOver;

  /// État actuel du salon.
  LobbyStatePayload get lobbyState => _buildLobby();

  /// Notifie chaque changement d'état (pour l'interface de l'hôte).
  Stream<void> get changes => _changes.stream;

  /// Chaque instantané public envoyé, dans l'ordre.
  Stream<TableStatePayload> get states => _states.stream;

  /// Joueurs éliminés qui attendent une réponse à leur demande de nouvelle
  /// chance, dans l'ordre des demandes.
  List<RebuyAsk> get rebuyAsks => [
    for (final id in _rebuyAsks)
      if (_memberById(id) case final m?) (id: id, pseudo: m.pseudo),
  ];

  /// Identifiants des joueurs inscrits, dans l'ordre d'arrivée.
  List<String> get playerIds => [for (final m in _members) m.id];

  /// Vrai si le joueur [playerId] est connecté.
  bool isConnected(String playerId) =>
      _memberById(playerId)?.connected ?? false;

  /// Sièges des joueurs qui regardent leurs cartes en ce moment.
  Set<int> get lookingSeats => {
    for (final m in _members)
      if (m.looking) ?m.seat,
  };

  /// Apparence choisie par chaque joueur, par identifiant.
  Map<String, PlayerStyle> get styles => {
    for (final m in _members) m.id: ?m.style,
  };

  /// Dernier geste de chaque siège.
  Map<int, SeatGesture> get gestures => _gestures;
  Map<int, SeatGesture> _gestures = const {};
  int _gestureCount = 0;

  /// Sièges dont les cartes sont publiques pour la main en cours.
  Set<int> get publicSeats => {
    ...?_game?.hand?.revealedSeats.where((s) => !_mucked.contains(s)),
    ..._shownByChoice,
  };

  /// Vrai si le joueur [playerId] est marqué absent.
  bool isAbsent(String playerId) => _memberById(playerId)?.absent ?? false;

  /// Banque de temps restante du joueur [playerId], en millisecondes.
  int timeBankOf(String playerId) => _memberById(playerId)?.timeBankMs ?? 0;

  /// Identifiant de la demande d'action en cours, s'il y en a une.
  int? get currentRequestId => _request?.id;

  /// Échéance de la demande d'action en cours (heure de l'hôte).
  int? get currentDeadline => _request?.deadline;

  // ---------------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------------

  /// Une connexion authentifiée s'ouvre (après la poignée de main).
  void attach(HostLink link) {
    if (_closed) {
      link.close(CloseCodes.goingAway, 'Table fermée');
      return;
    }
    _sessions[link] = _Session(link, _clock.nowMs());
    _sweepTask ??= _clock.every(timings.sweepInterval, _sweep);
  }

  /// La connexion [link] est fermée (par le client, le réseau ou l'hôte).
  void detach(HostLink link) {
    final session = _sessions.remove(link);
    if (session == null) return;
    final member = session.member;
    if (member == null || member.session != session) return;
    member.session = null;
    _setLooking(member, looking: false);
    _log('Déconnexion : ${member.pseudo}.');
    _afterConnectionChange(member, TableEventType.disconnected);
  }

  /// Message reçu sur [link] (déjà déchiffré et vérifié par le canal).
  void handle(HostLink link, ProtocolMessage message) {
    final session = _sessions[link];
    if (session == null || _closed) return;
    session.lastSeen = _clock.nowMs();
    try {
      _dispatch(session, message);
    } on FormatException catch (e) {
      if (session.member == null) {
        _refuse(session, ErrorCode.trameInvalide, e.message);
      } else {
        _sendError(session, ErrorCode.trameInvalide, details: e.message);
      }
    } on Object catch (e, stack) {
      _log('Erreur interne : $e\n$stack');
      _sendError(session, ErrorCode.erreurInterne);
    }
  }

  // ---------------------------------------------------------------------------
  // Commandes de l'hôte (appels directs depuis son interface)
  // ---------------------------------------------------------------------------

  /// Indique quel joueur est la personne qui tient l'hôte.
  void markHostPlayer(String? playerId) {
    _hostPlayerId = playerId;
    _broadcastLobby();
  }

  /// Remplace la configuration (salon ou fin de partie uniquement).
  void updateConfig(TableConfig config) {
    if (_phase == TablePhase.playing) {
      throw const HostCommandException(
        'La configuration ne peut pas changer pendant la partie.',
      );
    }
    final errors = config.validate();
    if (errors.isNotEmpty) throw HostCommandException(errors.first);
    if (_members.length > config.maxPlayers) {
      throw const HostCommandException(
        'Il y a déjà plus de joueurs que ce maximum.',
      );
    }
    _config = config;
    _broadcastLobby();
  }

  /// Lance la partie avec les joueurs inscrits (sièges tirés au sort).
  void startGame() {
    if (_closed) throw const HostCommandException('La table est fermée.');
    if (_phase == TablePhase.playing) {
      throw const HostCommandException('La partie est déjà lancée.');
    }
    _removeDeparted();
    if (_members.length < TableConfig.minPlayers) {
      throw const HostCommandException('Il faut au moins 2 joueurs.');
    }
    _gameNumber++;
    final game = Game.create(
      config: _config,
      playerIds: [for (final m in _members) m.id],
      random: _random,
      deckFactory: _deckFactory,
    );
    _game = game;
    _pseudoById
      ..clear()
      ..addEntries(_members.map((m) => MapEntry(m.id, m.pseudo)));
    final bank = timings.scale(_config.timeBank).inMilliseconds;
    for (final m in _members) {
      m
        ..seat = game.seatOf(m.id)
        ..absent = false
        ..consecutiveTimeouts = 0
        ..timeBankMs = bank
        ..looking = false
        ..refusedAt = null;
    }
    _forgetShownHands();
    _gestures = const {};
    _phase = TablePhase.playing;
    _paused = false;
    _request = null;
    _lastExpired = null;
    _lastGameOver = null;
    _rebuyAsks.clear();
    _pendingEvents.clear();
    _log('Partie $_gameNumber lancée avec ${_members.length} joueurs.');

    final start = StartGamePayload(
      gameNumber: _gameNumber,
      config: _config,
      seats: [
        for (final p in game.players)
          SeatAssignment(
            seat: p.seat,
            playerId: p.id,
            pseudo: _pseudoById[p.id]!,
            stack: p.stack,
          ),
      ],
    );
    _broadcast(MessageType.startGame, start.toJson());
    _broadcastLobby();

    final now = _clock.nowMs();
    if (_config.levelDuration case final level?) {
      _levelTimer.start(now + timings.scale(level).inMilliseconds, _onLevel);
    }
    _nextHandAt = now + timings.gameStartDelay.inMilliseconds;
    _stepTimer.start(_nextHandAt!, _onNextHand);
    _publish();
  }

  /// Met la partie en pause. Renvoie faux si ce n'est pas possible.
  bool pause() {
    if (_phase != TablePhase.playing || _paused) return false;
    _paused = true;
    _pausedAt = _clock.nowMs();
    _actionTimer.freeze();
    _stepTimer.freeze();
    _levelTimer.freeze();
    _pendingEvents.add(const TableEvent(TableEventType.pause));
    _log('Pause.');
    _publish();
    return true;
  }

  /// Reprend la partie. Renvoie faux si elle n'était pas en pause.
  bool resume() {
    if (!_paused) return false;
    final delta = _clock.nowMs() - _pausedAt;
    _paused = false;
    final request = _request;
    if (request != null) {
      request.deadline += delta;
      if (request.bankStartedAt case final started?) {
        request.bankStartedAt = started + delta;
      }
    }
    if (_nextHandAt != null) _nextHandAt = _nextHandAt! + delta;
    _actionTimer.shiftAndRearm(delta);
    _stepTimer.shiftAndRearm(delta);
    _levelTimer.shiftAndRearm(delta);
    _pendingEvents.add(const TableEvent(TableEventType.resume));
    _log('Reprise.');
    _publish();
    if (request != null) _sendRequest(request);
    return true;
  }

  /// Exclut le joueur [playerId]. Dans le salon, il est retiré ; pendant la
  /// partie, il se couche, puis il est éliminé et ses jetons sont partagés
  /// entre les autres.
  /// Un joueur déjà parti peut être exclu aussi : sa place se libère.
  void kick(String playerId) {
    final member = _memberById(playerId);
    if (member == null) throw const HostCommandException('Joueur inconnu.');
    if (member.id == _hostPlayerId) {
      throw const HostCommandException("L'hôte ne peut pas s'exclure.");
    }
    _log('Exclusion : ${member.pseudo}.');
    final session = member.session;
    if (session != null) {
      _sendError(session, ErrorCode.excluParHote, fatal: true);
      _closeSession(session, CloseCodes.refused, ErrorCode.excluParHote.wire);
    }
    _depart(member, expelled: true);
  }

  /// Accepte la nouvelle chance demandée par [playerId] : il reçoit le tapis
  /// de départ et revient à la prochaine main. Une partie finie reprend.
  /// Renvoie faux si la demande n'a plus d'objet.
  bool acceptRebuy(String playerId) {
    final member = _memberById(playerId);
    if (member == null || !_rebuyAsks.contains(playerId)) return false;
    if (!_canRebuy(member)) {
      _refuseRebuy(member);
      return false;
    }
    _grantRebuy(member);
    return true;
  }

  /// Refuse la nouvelle chance demandée par [playerId] : il pourra la
  /// redemander après la main suivante.
  void refuseRebuy(String playerId) {
    final member = _memberById(playerId);
    if (member != null && _rebuyAsks.contains(playerId)) _refuseRebuy(member);
  }

  /// Ferme la table : toutes les connexions sont fermées.
  void close() {
    if (_closed) return;
    _closed = true;
    for (final s in _sessions.values.toList()) {
      s.link.close(CloseCodes.goingAway, 'Table fermée');
    }
    _sessions.clear();
    for (final m in _members) {
      m.session = null;
    }
    _actionTimer.cancel();
    _stepTimer.cancel();
    _levelTimer.cancel();
    _sweepTask?.cancel();
    _sweepTask = null;
    unawaited(_changes.close());
    unawaited(_states.close());
  }

  // ---------------------------------------------------------------------------
  // Messages reçus
  // ---------------------------------------------------------------------------

  void _dispatch(_Session session, ProtocolMessage message) {
    final member = session.member;
    final payload = message.payload;
    if (member == null) {
      switch (message.type) {
        case MessageType.join:
          _onJoin(session, JoinPayload.fromJson(payload));
        case MessageType.reconnect:
          _onReconnect(session, ReconnectPayload.fromJson(payload));
        default:
          _refuse(
            session,
            ErrorCode.trameInvalide,
            'JOIN ou RECONNECT attendu',
          );
      }
      return;
    }
    switch (message.type) {
      case MessageType.ping:
        final ping = PingPayload.fromJson(payload);
        _send(
          member,
          MessageType.pong,
          PongPayload(t0: ping.t0, hostTime: _clock.nowMs()).toJson(),
        );
      case MessageType.playerAction:
        _onAction(member, PlayerActionPayload.fromJson(payload));
      case MessageType.sitBack:
        _onSitBack(member);
      case MessageType.look:
        _setLooking(member, looking: LookPayload.fromJson(payload).looking);
      case MessageType.showHand:
        _onShowHand(member, ShowHandPayload.fromJson(payload));
      case MessageType.gesture:
        _onGesture(member, GesturePayload.fromJson(payload).gesture);
      case MessageType.askRebuy:
        _onAskRebuy(member);
      case MessageType.setStyle:
        final style = SetStylePayload.fromJson(payload).style;
        if (style == member.style) return;
        member.style = style;
        _broadcastLobby();
        _notify();
      case MessageType.leave:
        _log('Départ : ${member.pseudo}.');
        _closeSession(session, CloseCodes.normal, 'Au revoir');
        _depart(member);
      case MessageType.join || MessageType.reconnect:
        _sendError(session, ErrorCode.trameInvalide, details: 'Déjà connecté.');
      default:
        _sendError(session, ErrorCode.trameInvalide);
    }
  }

  void _onJoin(_Session session, JoinPayload join) {
    if (_phase == TablePhase.playing) {
      _refuse(session, ErrorCode.partieDejaLancee);
      return;
    }
    final pseudo = join.pseudo.trim();
    final length = pseudo.runes.length;
    if (length < 1 ||
        length > maxPseudoLength ||
        pseudo.runes.any((r) => r < 0x20 || (r >= 0x7F && r < 0xA0))) {
      _refuse(session, ErrorCode.pseudoInvalide);
      return;
    }
    final lower = pseudo.toLowerCase();
    if (_members.any((m) => m.pseudo.toLowerCase() == lower)) {
      _refuse(session, ErrorCode.pseudoPris);
      return;
    }
    if (_members.length >= _config.maxPlayers) {
      _refuse(session, ErrorCode.tablePleine);
      return;
    }
    final member =
        _Member(
            id: 'p${_nextPlayerNumber++}',
            pseudo: pseudo,
            // Le jeton est un secret : toujours tiré d'une source sûre.
            token: generatePlayerToken(),
          )
          ..signals = join.signals
          ..gestures = join.gestures;
    _members.add(member);
    member.session = session;
    session.member = member;
    _log('Arrivée : $pseudo (${member.id}).');
    _sendJoinAck(member, reconnected: false);
    _broadcastLobby();
    _notify();
  }

  void _onReconnect(_Session session, ReconnectPayload reconnect) {
    _Member? member;
    for (final m in _members) {
      if (!m.departed && m.token == reconnect.playerToken) member = m;
    }
    if (member == null) {
      _refuse(session, ErrorCode.jetonJoueurInvalide);
      return;
    }
    final zombie = member.session;
    if (zombie != null) {
      // Ancienne connexion encore ouverte : elle est remplacée.
      zombie.member = null;
      _closeSession(zombie, CloseCodes.replaced, 'Connexion remplacée');
    }
    member
      ..session = session
      ..signals = reconnect.signals
      ..gestures = reconnect.gestures;
    session.member = member;
    _log('Retour : ${member.pseudo} (version ${reconnect.lastStateVersion}).');
    _sendJoinAck(member, reconnected: true);
    _sendLobby(member);
    final game = _game;
    if (game != null && _lastTableState != null) {
      _sendStartGame(member, game);
      _send(member, MessageType.tableState, _snapshot().toJson());
      _sendPrivateCards(member);
      final request = _request;
      if (request != null && request.playerId == member.id) {
        _sendRequest(request);
      }
      final looking = lookingSeats;
      if (looking.isNotEmpty && member.signals) {
        _send(member, MessageType.looking, _lookingJson(looking));
      }
      if (_lastGameOver case final over?) {
        _send(member, MessageType.gameOver, over.toJson());
      }
    }
    _afterConnectionChange(member, TableEventType.reconnected);
  }

  // ---------------------------------------------------------------------------
  // Regards et cartes montrées par choix
  // ---------------------------------------------------------------------------

  void _setLooking(_Member member, {required bool looking}) {
    final seat = member.seat;
    final player = seat == null ? null : _game?.hand?.player(seat);
    // On ne regarde que des cartes que l'on tient encore.
    final allowed =
        looking &&
        _phase == TablePhase.playing &&
        player != null &&
        !player.hasFolded;
    if (member.looking == allowed) return;
    member.looking = allowed;
    _broadcastLooking();
  }

  void _clearLooking() {
    if (_members.every((m) => !m.looking)) return;
    for (final m in _members) {
      m.looking = false;
    }
    _broadcastLooking();
  }

  JsonMap _lookingJson(Set<int> seats) =>
      LookingPayload(handNumber: _game?.handNumber ?? 0, seats: seats).toJson();

  void _broadcastLooking() {
    final json = jsonEncode(_lookingJson(lookingSeats));
    onBroadcast?.call(MessageType.looking, json);
    for (final m in _members) {
      if (m.signals) _sendEncoded(m, MessageType.looking, json);
    }
    _notify();
  }

  /// Un joueur encore en jeu fait un geste : toute la table le voit. Un geste
  /// inconnu ou trop rapproché du précédent est ignoré sans erreur.
  void _onGesture(_Member member, TableGesture? gesture) {
    final seat = member.seat;
    if (gesture == null || seat == null || _phase != TablePhase.playing) return;
    if (_game?.players[seat].isEliminated ?? true) return;
    final now = _clock.nowMs();
    final last = member.gestureAt;
    if (last != null && now - last < timings.gestureGap.inMilliseconds) return;
    member.gestureAt = now;
    _gestures = {
      ..._gestures,
      seat: (gesture: gesture, serial: ++_gestureCount),
    };
    final json = jsonEncode(
      GesturedPayload(seat: seat, gesture: gesture).toJson(),
    );
    onBroadcast?.call(MessageType.gestured, json);
    for (final m in _members) {
      if (m.gestures) _sendEncoded(m, MessageType.gestured, json);
    }
    _notify();
  }

  /// Le joueur montre ses cartes entre deux mains. Une demande arrivée trop
  /// tard, ou sans objet, est ignorée : ce n'est pas une erreur de jeu.
  void _onShowHand(_Member member, ShowHandPayload show) {
    final hand = _game?.hand;
    final seat = member.seat;
    if (hand == null || seat == null) return;
    if (hand.phase != HandPhase.complete ||
        hand.handNumber != show.handNumber) {
      return;
    }
    final player = hand.player(seat);
    if (player == null || player.hasFolded || publicSeats.contains(seat)) {
      return;
    }
    _shownByChoice.add(seat);
    _pendingEvents.add(
      TableEvent(TableEventType.show, {
        'seat': seat,
        'cards': cardsToWire(player.holeCards),
      }),
    );
    _broadcast(MessageType.showdown, buildShowdown(hand, publicSeats).toJson());
    _publish();
  }

  // ---------------------------------------------------------------------------
  // Nouvelle chance
  // ---------------------------------------------------------------------------

  /// Vrai si [member] est éliminé et peut revenir dans la partie, en cours ou
  /// tout juste finie.
  bool _canRebuy(_Member member) {
    final game = _game;
    final seat = member.seat;
    if (game == null || seat == null || member.departed) return false;
    if (_phase == TablePhase.lobby || !game.players[seat].isEliminated) {
      return false;
    }
    // Après la fin, il faut encore quelqu'un contre qui jouer.
    return _phase == TablePhase.playing ||
        game.players.every((p) => p.isEliminated || _memberById(p.id) != null);
  }

  void _onAskRebuy(_Member member) {
    // Sans objet : ce n'est pas une erreur de jeu.
    if (!_canRebuy(member) || _rebuyAsks.contains(member.id)) return;
    if (member.id == _hostPlayerId) {
      _grantRebuy(member);
      return;
    }
    if (member.refusedAt == _game!.handNumber) {
      // Déjà refusé : l'hôte n'est pas dérangé deux fois de suite.
      _refuseRebuy(member);
      return;
    }
    _log('Nouvelle chance demandée : ${member.pseudo}.');
    _rebuyAsks.add(member.id);
    _publish();
  }

  void _refuseRebuy(_Member member) {
    _rebuyAsks.remove(member.id);
    member.refusedAt = _game?.handNumber;
    _pendingEvents.add(
      TableEvent(TableEventType.rebuyRefused, {'seat': member.seat}),
    );
    _publish();
  }

  void _grantRebuy(_Member member) {
    _log('Nouvelle chance : ${member.pseudo}.');
    _rebuyAsks.remove(member.id);
    member
      ..refusedAt = null
      ..absent = false
      ..consecutiveTimeouts = 0;
    final events = _game!.rebuy(member.seat!, _config.startingStack);
    _pendingEvents.addAll(events.map(encodeGameEvent));
    if (_phase == TablePhase.over) _resumeGame();
    _publish();
    _broadcastLobby();
  }

  /// La partie finie reprend : un joueur est revenu.
  void _resumeGame() {
    _phase = TablePhase.playing;
    _lastGameOver = null;
    final now = _clock.nowMs();
    if (_config.levelDuration case final level?
        when _game!.pendingLevelIndex < _config.blindStructure.lastIndex) {
      _levelTimer.start(now + timings.scale(level).inMilliseconds, _onLevel);
    }
    _nextHandAt = now + timings.betweenHands.inMilliseconds;
    _stepTimer.start(_nextHandAt!, _onNextHand);
  }

  void _forgetShownHands() {
    _mucked = const {};
    _shownByChoice.clear();
  }

  void _onSitBack(_Member member) {
    if (!member.absent || member.departed) return;
    member
      ..absent = false
      ..consecutiveTimeouts = 0;
    _pendingEvents.add(TableEvent(TableEventType.back, {'seat': ?member.seat}));
    final request = _request;
    if (request != null && request.playerId == member.id && request.auto) {
      // Le joueur revient pendant son action automatique : il retrouve un
      // minuteur complet.
      _actionTimer.cancel();
      _request = null;
      _openRequest(request.seat);
      _publish();
      _sendRequest(_request!);
      return;
    }
    if (_phase == TablePhase.playing) _publish();
  }

  /// Erreur pour une action qui ne vise pas la demande en cours :
  /// `TEMPS_ECOULE` si c'est la dernière demande expirée de ce joueur,
  /// `ACTION_PERIMEE` sinon.
  ErrorCode _staleCode(_Member member, PlayerActionPayload action) {
    final expired = _lastExpired;
    final late =
        expired != null &&
        expired.requestId == action.requestId &&
        expired.playerId == member.id;
    return late ? ErrorCode.tempsEcoule : ErrorCode.actionPerimee;
  }

  void _onAction(_Member member, PlayerActionPayload action) {
    final game = _game;
    final seat = member.seat;
    // 1. Joueur assis dans une partie en cours.
    if (_phase != TablePhase.playing || game == null || seat == null) {
      // Une réponse tardive à une demande passée (la partie s'est terminée
      // entre-temps) est périmée, pas interdite.
      final past = action.requestId >= 1 && action.requestId <= _requestCounter;
      _sendError(
        member.session!,
        past ? _staleCode(member, action) : ErrorCode.actionInterdite,
        requestId: action.requestId,
        details: past
            ? null
            : _phase == TablePhase.playing
            ? "Vous n'êtes pas assis."
            : 'Aucune partie en cours.',
      );
      return;
    }
    // 2. Pas de pause.
    if (_paused) {
      _sendError(
        member.session!,
        ErrorCode.partieEnPause,
        requestId: action.requestId,
      );
      return;
    }
    // Un minuteur échu mais pas encore exécuté passe avant l'action.
    _actionTimer.fireIfDue();
    // 3. Main et demande en cours.
    final request = _request;
    if (request == null ||
        action.handNumber != game.handNumber ||
        action.requestId != request.id) {
      _sendError(
        member.session!,
        _staleCode(member, action),
        requestId: action.requestId,
      );
      return;
    }
    // 4. Bon joueur.
    if (request.seat != seat) {
      _sendError(
        member.session!,
        ErrorCode.pasVotreTour,
        requestId: action.requestId,
      );
      return;
    }
    // 5 et 6. Action légale et montant valide.
    if (action.amountMalformed) {
      _rejectAndRepeat(
        member,
        request,
        ErrorCode.montantInvalide,
        'Le montant doit être un entier positif.',
      );
      return;
    }
    final engineAction = action.toAction();
    final violation = game.validate(seat, engineAction);
    if (violation != null) {
      _rejectAndRepeat(
        member,
        request,
        errorCodeFor(violation),
        violation.messageFr,
      );
      return;
    }
    // 7. Avant l'échéance (plus la tolérance).
    final now = _clock.nowMs();
    if (now > request.deadline + timings.actionGrace.inMilliseconds) {
      _sendError(
        member.session!,
        ErrorCode.tempsEcoule,
        requestId: action.requestId,
      );
      return;
    }
    // Action acceptée.
    if (request.usingTimeBank && request.bankStartedAt != null) {
      final used = (now - request.bankStartedAt!).clamp(0, member.timeBankMs);
      member.timeBankMs -= used;
    }
    member.consecutiveTimeouts = 0;
    if (member.absent && !member.departed) {
      member.absent = false;
      _pendingEvents.add(TableEvent(TableEventType.back, {'seat': seat}));
    }
    _actionTimer.cancel();
    _request = null;
    _handleEngineEvents(game.act(seat, engineAction));
  }

  void _rejectAndRepeat(
    _Member member,
    _Request request,
    ErrorCode code,
    String details,
  ) {
    _sendError(member.session!, code, requestId: request.id, details: details);
    // Même demande, même échéance.
    _sendRequest(request);
  }

  // ---------------------------------------------------------------------------
  // Déroulement de la partie
  // ---------------------------------------------------------------------------

  void _onNextHand() {
    final game = _game;
    if (game == null || _phase != TablePhase.playing || game.isOver) return;
    _nextHandAt = null;
    _forgetShownHands();
    _clearLooking();
    final events = game.startHand();
    final dealt = events.indexWhere((e) => e is HoleCardsDealt);
    final before = dealt < 0 ? events : events.sublist(0, dealt);
    final after = dealt < 0 ? const <GameEvent>[] : events.sublist(dealt);
    // Début de main et blinds, puis les cartes privées, puis la donne.
    _pendingEvents.addAll(before.map(encodeGameEvent));
    _publish(cardsDealt: false);
    for (final m in _members) {
      _sendPrivateCards(m);
    }
    _handleEngineEvents(after);
  }

  void _onAdvance() {
    final game = _game;
    if (game == null || _phase != TablePhase.playing) return;
    _handleEngineEvents(game.advance());
  }

  void _onLevel() {
    final game = _game;
    if (game == null || _phase != TablePhase.playing) return;
    game.scheduleNextLevel();
    final next = _config.blindStructure.levelAt(game.pendingLevelIndex);
    _pendingEvents.add(
      TableEvent(TableEventType.levelNext, {
        'level': game.pendingLevelIndex,
        'sb': next.smallBlind,
        'bb': next.bigBlind,
      }),
    );
    if (game.pendingLevelIndex < _config.blindStructure.lastIndex) {
      final duration = timings.scale(_config.levelDuration!).inMilliseconds;
      _levelTimer.start(_clock.nowMs() + duration, _onLevel);
    }
    _publish();
  }

  /// Le minuteur d'action est échu (échéance + tolérance).
  void _onActionTimer() {
    final request = _request;
    final game = _game;
    if (request == null || game == null) return;
    final member = _memberById(request.playerId)!;
    if (!request.auto &&
        !request.usingTimeBank &&
        member.connected &&
        !member.absent &&
        member.timeBankMs > 0) {
      // Banque de temps automatique (décision D7).
      request
        ..usingTimeBank = true
        ..bankStartedAt = request.deadline
        ..deadline = request.deadline + member.timeBankMs;
      _actionTimer.start(
        request.deadline + timings.actionGrace.inMilliseconds,
        _onActionTimer,
      );
      _pendingEvents.add(
        TableEvent(TableEventType.timeBank, {
          'seat': request.seat,
          'bankMs': member.timeBankMs,
        }),
      );
      _publish();
      _sendRequest(request);
      return;
    }
    if (request.usingTimeBank) member.timeBankMs = 0;
    _request = null;
    _lastExpired = (requestId: request.id, playerId: member.id);
    if (!request.auto) {
      member.consecutiveTimeouts++;
      _pendingEvents.add(
        TableEvent(TableEventType.timeout, {'seat': request.seat}),
      );
      if (member.consecutiveTimeouts >= 2 && !member.absent) {
        member.absent = true;
        _pendingEvents.add(
          TableEvent(TableEventType.absent, {'seat': request.seat}),
        );
      }
    }
    _handleEngineEvents(game.timeout(request.seat));
  }

  /// Diffuse les conséquences d'une commande du moteur et prépare l'étape
  /// suivante.
  void _handleEngineEvents(List<GameEvent> events) {
    final game = _game!;
    for (final e in events.whereType<PlayerActed>()) {
      if (e.kind != ActionKind.fold) continue;
      if (_memberAtSeat(e.seat) case final m?) {
        _setLooking(m, looking: false);
      }
    }
    final mucked = muckedSeats(events);
    if (mucked.isNotEmpty) _mucked = mucked;
    _pendingEvents.addAll(
      events.map((e) => encodeGameEvent(e, mucked: mucked)),
    );
    final now = _clock.nowMs();
    final ended = events.whereType<HandEnded>().firstOrNull;
    final over = events.whereType<GameOver>().firstOrNull;

    if (ended != null && over == null) {
      final sidePots = max(0, events.whereType<PotAwarded>().length - 1);
      _nextHandAt =
          now +
          timings.betweenHands.inMilliseconds +
          sidePots * timings.perSidePot.inMilliseconds +
          (_someoneCanShow(game) ? timings.showChoice.inMilliseconds : 0) +
          (events.any((e) => e is PlayerEliminated)
              ? timings.elimination.inMilliseconds
              : 0);
    }
    final showdown = events.whereType<ShowdownEvaluated>().firstOrNull;
    if (showdown != null) {
      _broadcast(
        MessageType.showdown,
        buildShowdown(game.hand!, publicSeats).toJson(),
      );
    }
    if (ended != null) {
      _broadcast(
        MessageType.handResult,
        buildHandResult(events, ended, nextHandAt: _nextHandAt).toJson(),
      );
    }

    var newRequest = false;
    if (over != null) {
      _finishGame(over);
    } else {
      final hand = game.hand!;
      switch (hand.phase) {
        case HandPhase.betting:
          _openRequest(hand.toActSeat!);
          newRequest = true;
        case HandPhase.waitingAdvance:
          final delay = hand.isRevealed
              ? timings.runoutStreetDelay
              : timings.streetDelay;
          _stepTimer.start(now + delay.inMilliseconds, _onAdvance);
        case HandPhase.complete:
          _stepTimer.start(_nextHandAt!, _onNextHand);
        case HandPhase.notStarted:
          throw StateError('Main non commencée.');
      }
    }
    _publish();
    if (newRequest) _sendRequest(_request!);
    if (over != null) {
      _broadcast(MessageType.gameOver, _lastGameOver!.toJson());
      _broadcastLobby();
    }
  }

  /// Vrai si un joueur encore en lice a des cartes cachées à montrer.
  bool _someoneCanShow(Game game) {
    final public = publicSeats;
    return game.hand!.players.any(
      (p) => !p.hasFolded && !public.contains(p.seat),
    );
  }

  void _openRequest(int seat) {
    final game = _game!;
    final member = _memberAtSeat(seat)!;
    final auto = member.absent || member.departed;
    final now = _clock.nowMs();
    final base = auto
        ? timings.absentActionDelay
        : timings.scale(_config.actionTimeout);
    final request = _Request(
      id: ++_requestCounter,
      seat: seat,
      playerId: member.id,
      handNumber: game.handNumber,
      deadline: now + base.inMilliseconds,
      auto: auto,
    );
    _request = request;
    _actionTimer.start(
      auto
          ? request.deadline
          : request.deadline + timings.actionGrace.inMilliseconds,
      _onActionTimer,
    );
  }

  void _finishGame(GameOver over) {
    _phase = TablePhase.over;
    _paused = false;
    _actionTimer.cancel();
    _stepTimer.cancel();
    _levelTimer.cancel();
    _request = null;
    _nextHandAt = null;
    _clearLooking();
    _lastGameOver = GameOverPayload(
      gameNumber: _gameNumber,
      standings: [
        for (final s in over.standings)
          StandingResult(
            playerId: s.playerId,
            pseudo: _pseudoById[s.playerId] ?? '?',
            seat: s.seat,
            stack: s.stack,
            place: s.place ?? 1,
          ),
      ],
    );
    _log('Partie $_gameNumber terminée.');
  }

  // ---------------------------------------------------------------------------
  // Connexions et départs
  // ---------------------------------------------------------------------------

  void _afterConnectionChange(_Member member, TableEventType type) {
    if (_phase == TablePhase.playing && member.seat != null) {
      _pendingEvents.add(TableEvent(type, {'seat': member.seat}));
      _publish();
    }
    _broadcastLobby();
    _notify();
  }

  /// Le joueur quitte la table (départ, ou exclusion si [expelled]).
  void _depart(_Member member, {bool expelled = false}) {
    _rebuyAsks.remove(member.id);
    if (_phase != TablePhase.playing || member.seat == null) {
      _members.remove(member);
      _broadcastLobby();
      _notify();
      return;
    }
    // En pleine partie, son siège reste jusqu'à ce qu'il n'ait plus de
    // jetons : il devient absent pour de bon et son jeton n'est plus valable.
    if (!member.departed) {
      member
        ..departed = true
        ..absent = true;
      _pendingEvents.add(
        TableEvent(TableEventType.absent, {'seat': member.seat}),
      );
    }
    final events = expelled ? _game!.expel(member.seat!) : const <GameEvent>[];
    _pendingEvents.addAll(events.map(encodeGameEvent));
    final over = events.whereType<GameOver>().firstOrNull;
    if (over != null) _finishGame(over);
    final request = _request;
    if (request != null && request.playerId == member.id) {
      _actionTimer.start(_paused ? _pausedAt : _clock.nowMs(), _onActionTimer);
      // En pause, son action attend la reprise.
      if (_paused) _actionTimer.freeze();
    }
    _publish();
    if (over != null) {
      _broadcast(MessageType.gameOver, _lastGameOver!.toJson());
    }
    _broadcastLobby();
    _notify();
  }

  void _removeDeparted() {
    _members.removeWhere((m) => m.departed);
  }

  void _sweep() {
    final now = _clock.nowMs();
    final limit = timings.heartbeatTimeout.inMilliseconds;
    for (final session in _sessions.values.toList()) {
      if (now - session.lastSeen > limit) {
        _log('Silence : connexion fermée.');
        _closeSession(session, CloseCodes.silent, 'Aucune nouvelle');
      }
    }
  }

  void _closeSession(_Session session, int code, String reason) {
    session.link.close(code, reason);
    detach(session.link);
  }

  void _refuse(_Session session, ErrorCode code, [String? details]) {
    _sendError(session, code, fatal: true, details: details);
    final closeCode = code == ErrorCode.trameInvalide
        ? CloseCodes.protocolError
        : CloseCodes.refused;
    session.link.close(closeCode, code.wire);
    _sessions.remove(session.link);
  }

  // ---------------------------------------------------------------------------
  // Envois
  // ---------------------------------------------------------------------------

  void _publish({bool cardsDealt = true}) {
    if (_game == null) return;
    _stateVersion++;
    final state = _snapshot(
      events: List.unmodifiable(_pendingEvents),
      cardsDealt: cardsDealt,
    );
    _pendingEvents.clear();
    _lastTableState = state;
    _broadcast(MessageType.tableState, state.toJson());
    if (!_states.isClosed) _states.add(state);
    _notify();
  }

  TableStatePayload _snapshot({
    List<TableEvent> events = const [],
    bool cardsDealt = true,
  }) {
    final game = _game!;
    final view = TableView.fromGame(game);
    final public = publicSeats;
    final now = _paused ? _pausedAt : _clock.nowMs();
    final request = _request;
    final levelDue = _levelTimer.dueAt;
    return TableStatePayload(
      stateVersion: _stateVersion,
      gameNumber: _gameNumber,
      handNumber: view.handNumber,
      street: view.street,
      phase: view.phase == null ? null : WirePhase.fromEngine(view.phase!),
      board: view.board,
      pots: view.pots,
      potTotal: view.potTotal,
      currentBet: view.currentBet,
      buttonSeat: view.buttonSeat,
      smallBlindSeat: view.smallBlindSeat,
      bigBlindSeat: view.bigBlindSeat,
      level: LevelInfo(
        index: view.levelIndex,
        blinds: view.blinds,
        next: view.nextBlinds,
        pendingIndex: game.pendingLevelIndex,
        endsAt: _paused ? null : levelDue,
        remainingMs: _paused && levelDue != null
            ? max(0, levelDue - now)
            : null,
      ),
      paused: _paused,
      isOver: view.isOver,
      turn: request == null
          ? null
          : TurnInfo(
              seat: request.seat,
              deadline: request.deadline,
              remainingMs: max(0, request.deadline - now),
              usingTimeBank: request.usingTimeBank,
            ),
      nextHandAt: _paused ? null : _nextHandAt,
      totalChips: game.totalChips,
      rebuyAsks: {for (final id in _rebuyAsks) ?_memberById(id)?.seat},
      seats: [
        for (final s in view.seats)
          SeatState(
            seat: s.seat,
            playerId: s.playerId,
            pseudo: _pseudoById[s.playerId] ?? '?',
            stack: s.stack,
            bet: s.committedStreet,
            status: s.status,
            hasCards: cardsDealt && s.hasCards,
            cards: public.contains(s.seat)
                ? s.revealedCards ?? game.hand?.player(s.seat)?.holeCards
                : null,
            connected: _memberById(s.playerId)?.connected ?? false,
            absent: _memberById(s.playerId)?.absent ?? true,
            timeBankMs: _memberById(s.playerId)?.timeBankMs ?? 0,
          ),
      ],
      events: events,
    );
  }

  void _sendRequest(_Request request) {
    final member = _memberById(request.playerId);
    if (member == null || !member.connected || _paused) return;
    final legal = _game!.legalActionsFor(request.seat);
    if (legal == null) return;
    final now = _clock.nowMs();
    _send(
      member,
      MessageType.actionRequest,
      ActionRequestPayload(
        requestId: request.id,
        handNumber: request.handNumber,
        seat: request.seat,
        options: ActionOptions.fromLegal(legal),
        deadline: request.deadline,
        remainingMs: max(0, request.deadline - now),
        timeBankMs: member.timeBankMs,
        usingTimeBank: request.usingTimeBank,
      ).toJson(),
    );
  }

  void _sendPrivateCards(_Member member) {
    final hand = _game?.hand;
    final seat = member.seat;
    if (hand == null || seat == null || hand.phase == HandPhase.complete) {
      return;
    }
    final player = hand.player(seat);
    if (player == null || player.holeCards.length != 2) return;
    _send(
      member,
      MessageType.dealPrivate,
      DealPrivatePayload(
        handNumber: hand.handNumber,
        cards: player.holeCards,
      ).toJson(),
    );
  }

  void _sendJoinAck(_Member member, {required bool reconnected}) {
    _send(
      member,
      MessageType.joinAck,
      JoinAckPayload(
        playerId: member.id,
        playerToken: member.token,
        reconnected: reconnected,
        config: _config,
        hostTime: _clock.nowMs(),
      ).toJson(),
    );
  }

  void _sendStartGame(_Member member, Game game) {
    _send(
      member,
      MessageType.startGame,
      StartGamePayload(
        gameNumber: _gameNumber,
        config: game.config,
        seats: [
          for (final p in game.players)
            SeatAssignment(
              seat: p.seat,
              playerId: p.id,
              pseudo: _pseudoById[p.id] ?? '?',
              stack: game.config.startingStack,
            ),
        ],
      ).toJson(),
    );
  }

  LobbyStatePayload _buildLobby() => LobbyStatePayload(
    phase: _phase,
    players: [
      for (final m in _members)
        if (!m.departed)
          LobbyPlayer(
            id: m.id,
            pseudo: m.pseudo,
            connected: m.connected,
            isHost: m.id == _hostPlayerId,
            style: m.style,
          ),
    ],
    maxPlayers: _config.maxPlayers,
    config: _config,
    canStart:
        _phase != TablePhase.playing &&
        _members.where((m) => !m.departed).length >= TableConfig.minPlayers,
    hostPlays: _hostPlayerId != null,
  );

  void _sendLobby(_Member member) =>
      _send(member, MessageType.lobbyState, _buildLobby().toJson());

  void _broadcastLobby() {
    if (_closed) return;
    final json = jsonEncode(_buildLobby().toJson());
    for (final m in _members) {
      _sendEncoded(m, MessageType.lobbyState, json);
    }
  }

  void _broadcast(MessageType type, JsonMap payload) {
    final json = jsonEncode(payload);
    onBroadcast?.call(type, json);
    for (final m in _members) {
      _sendEncoded(m, type, json);
    }
  }

  void _send(_Member member, MessageType type, JsonMap payload) =>
      _sendEncoded(member, type, jsonEncode(payload));

  void _sendEncoded(_Member member, MessageType type, String json) {
    final session = member.session;
    if (session == null) return;
    onOutgoing?.call(member.id, type, json);
    session.link.send(type, json);
  }

  void _sendError(
    _Session session,
    ErrorCode code, {
    String? details,
    int? requestId,
    bool fatal = false,
  }) {
    final json = jsonEncode(
      ErrorPayload(
        code: code,
        fatal: fatal,
        details: details,
        requestId: requestId,
      ).toJson(),
    );
    final member = session.member;
    if (member != null) onOutgoing?.call(member.id, MessageType.error, json);
    session.link.send(MessageType.error, json);
  }

  // ---------------------------------------------------------------------------
  // Utilitaires
  // ---------------------------------------------------------------------------

  _Member? _memberById(String id) {
    for (final m in _members) {
      if (m.id == id) return m;
    }
    return null;
  }

  _Member? _memberAtSeat(int seat) {
    for (final m in _members) {
      if (m.seat == seat) return m;
    }
    return null;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _log(String message) => onLog?.call(message);
}

/// Joueur inscrit à la table.
final class _Member {
  _Member({required this.id, required this.pseudo, required this.token});

  final String id;
  final String pseudo;
  final String token;
  _Session? session;
  int? seat;
  bool absent = false;
  bool departed = false;
  int consecutiveTimeouts = 0;
  int timeBankMs = 0;

  /// Son appli comprend `LOOKING`.
  bool signals = false;

  /// Il regarde ses cartes en ce moment.
  bool looking = false;

  /// Son appli comprend `GESTURED`.
  bool gestures = false;

  /// Main pendant laquelle l'hôte lui a refusé une nouvelle chance.
  int? refusedAt;

  /// Son personnage, ses cartes et ses jetons, s'il les a choisis.
  PlayerStyle? style;

  /// Heure de son dernier geste.
  int? gestureAt;

  bool get connected => session != null;
}

/// Connexion ouverte.
final class _Session {
  _Session(this.link, this.lastSeen);

  final HostLink link;
  int lastSeen;
  _Member? member;
}

/// Demande d'action en cours.
final class _Request {
  _Request({
    required this.id,
    required this.seat,
    required this.playerId,
    required this.handNumber,
    required this.deadline,
    required this.auto,
  });

  final int id;
  final int seat;
  final String playerId;
  final int handNumber;
  int deadline;
  bool usingTimeBank = false;
  int? bankStartedAt;

  /// Vrai pour l'action automatique rapide d'un joueur absent.
  final bool auto;
}

/// Minuteur de l'hôte qui peut être figé (pause) puis décalé.
final class _HostTimer {
  _HostTimer(this._clock);

  final Clock _clock;
  ScheduledTask? _task;
  void Function()? _callback;

  /// Échéance (heure de l'hôte), ou `null` si le minuteur est inactif.
  int? dueAt;

  void start(int due, void Function() callback) {
    cancel();
    dueAt = due;
    _callback = callback;
    _arm();
  }

  void _arm() {
    final delay = max(0, dueAt! - _clock.nowMs());
    _task = _clock.schedule(Duration(milliseconds: delay), _fire);
  }

  void _fire() {
    final callback = _callback;
    _task = null;
    dueAt = null;
    _callback = null;
    callback?.call();
  }

  void cancel() {
    _task?.cancel();
    _task = null;
    dueAt = null;
    _callback = null;
  }

  /// Fige le minuteur (pause) en gardant son échéance.
  void freeze() {
    _task?.cancel();
    _task = null;
  }

  /// Décale l'échéance de [delta] ms et réarme le minuteur (reprise).
  void shiftAndRearm(int delta) {
    if (dueAt == null) return;
    dueAt = dueAt! + delta;
    _arm();
  }

  /// Exécute tout de suite le minuteur s'il est échu.
  void fireIfDue() {
    final due = dueAt;
    if (due == null || _task == null || _clock.nowMs() < due) return;
    _task!.cancel();
    _fire();
  }
}
