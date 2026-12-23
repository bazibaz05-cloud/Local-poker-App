import 'dart:async';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../client/client_timings.dart';
import '../client/poker_client.dart';
import '../client/wire_socket.dart';
import '../protocol/error_code.dart';
import '../protocol/game_payloads.dart';
import '../protocol/player_style.dart';
import '../protocol/session_payloads.dart';
import '../protocol/table_event.dart';
import '../util/clock.dart';
import 'bot_strategy.dart';
import 'invariants.dart';

/// Probabilités du mode chaos, tirées à chaque demande d'action.
final class ChaosSettings {
  /// Crée les réglages.
  const ChaosSettings({
    this.invalidAction = 0.05,
    this.duplicateAction = 0.04,
    this.staleAction = 0.03,
    this.slowResponse = 0.03,
    this.disconnect = 0.012,
    this.replay = 0.006,
    this.tamper = 0.004,
    this.freeze = 0.003,
  });

  /// Aucun chaos.
  static const ChaosSettings none = ChaosSettings(
    invalidAction: 0,
    duplicateAction: 0,
    staleAction: 0,
    slowResponse: 0,
    disconnect: 0,
    replay: 0,
    tamper: 0,
    freeze: 0,
  );

  /// Action invalide (montant ou type), avant la bonne réponse.
  final double invalidAction;

  /// Même action envoyée deux fois.
  final double duplicateAction;

  /// Action portant un ancien `requestId`.
  final double staleAction;

  /// Réponse trop lente (banque de temps ou dépassement).
  final double slowResponse;

  /// Coupure brutale de la connexion.
  final double disconnect;

  /// Trame rejouée.
  final double replay;

  /// Trame chiffrée altérée.
  final double tamper;

  /// Application gelée (plus rien n'est envoyé ni lu).
  final double freeze;
}

enum _ActionChaos { none, invalid, stale, slow, duplicate }

/// Erreur que le bot s'attend à recevoir.
final class _Expectation {
  _Expectation(this.codes, {this.requestId, this.mandatory = false});

  final Set<ErrorCode> codes;
  final int? requestId;

  /// Vrai si l'erreur doit arriver (action invalide) ; faux si elle peut
  /// arriver (réponse lente).
  final bool mandatory;
}

/// Bot : un vrai [PokerClient], une stratégie et, en option, du chaos.
///
/// Le bot vérifie aussi, de son côté, que chaque erreur reçue était
/// attendue et que les jetons sont conservés dans chaque instantané.
final class BotClient {
  /// Crée un bot.
  BotClient({
    required this.name,
    required this.strategy,
    required this.random,
    required this.ledger,
    required Clock clock,
    required ClientTimings timings,
    required this.actionTimeout,
    this.chaos = ChaosSettings.none,
    this.thinkTime = Duration.zero,
    this.lookChance = 0.5,
    this.showChance = 0.25,
    this.friend,
    PlayerStyle? style,
    this.freezeDuration = const Duration(seconds: 15),
    WireConnector connector = connectWebSocket,
  }) : _clock = clock,
       client = PokerClient(
         clock: clock,
         timings: timings,
         connector: connector,
       )..style = style;

  /// Pseudo du bot.
  final String name;

  /// Stratégie de jeu.
  final BotStrategy strategy;

  /// Tirages du bot.
  final Random random;

  /// Registre partagé de la simulation.
  final SimulationLedger ledger;

  /// Réglages du chaos.
  final ChaosSettings chaos;

  /// Temps de réflexion maximal d'une réponse normale.
  final Duration thinkTime;

  /// Probabilité de regarder ses cartes avant de parler.
  final double lookChance;

  /// Probabilité de montrer ses cartes après une main.
  final double showChance;

  /// Pseudo du joueur aux gestes duquel le bot répond parfois.
  final String? friend;

  /// Minuteur d'action de la table (pour calibrer les réponses lentes).
  final Duration actionTimeout;

  /// Durée d'un gel (assez longue pour que l'hôte coupe la connexion).
  final Duration freezeDuration;

  /// Client réseau du bot.
  final PokerClient client;

  final Clock _clock;
  StreamSubscription<ClientEvent>? _subscription;
  final List<_Expectation> _expectations = [];
  final Map<int, int> _answered = {};
  final Set<int> _rejected = {};
  final List<int> _pastRequests = [];
  int _epoch = 0;
  final Set<int> _timedOut = {};
  bool _stopped = false;
  bool _sittingBack = false;

  /// Rejoint la table.
  Future<void> join(HostTarget target) async {
    _subscription = client.events.listen(_onEvent);
    await client.join(target, name);
  }

  /// Arrête le bot.
  Future<void> stop() async {
    _stopped = true;
    await _subscription?.cancel();
    await client.close();
  }

  void _onEvent(ClientEvent event) {
    if (_stopped) return;
    switch (event) {
      case StatusChanged(:final status, :final failure):
        if (status == ConnectionStatus.reconnecting) {
          // Les erreurs de l'ancienne connexion n'arriveront plus.
          _expectations.clear();
          _epoch++;
        } else if (status == ConnectionStatus.failed) {
          ledger.violation(
            '$name : connexion abandonnée (${failure?.message}).',
          );
        }
      case MessageReceived(:final change):
        switch (change.payload) {
          case final ActionRequestPayload request:
            _onRequest(request);
          case final TableStatePayload state:
            _onTable(state, animate: change.animate);
          case final HandResultPayload result:
            _onResult(result);
          case final GesturedPayload seen:
            _onGesture(seen);
          case final ErrorPayload error:
            _onError(error);
          default:
        }
      case StageChanged() || ActionSent():
    }
  }

  /// Entre deux mains : montre parfois ses cartes ([showChance]).
  void _onResult(HandResultPayload result) {
    if (random.nextDouble() >= showChance) return;
    final wait = 300 + random.nextInt(1500);
    _later(
      thinkTime == Duration.zero ? Duration.zero : Duration(milliseconds: wait),
      () => client.showHand(result.handNumber),
    );
  }

  /// Répond une fois sur trois au geste de [friend], jamais à un autre bot :
  /// ils se répondraient sans fin.
  void _onGesture(GesturedPayload seen) {
    final gesture = seen.gesture;
    final from = client.model.table?.seats
        .where((s) => s.seat == seen.seat)
        .firstOrNull;
    if (friend == null || from?.pseudo != friend || gesture == null) return;
    if (random.nextInt(3) != 0) return;
    final answer = switch (gesture) {
      TableGesture.burp || TableGesture.fist => TableGesture.drum,
      TableGesture.drum => TableGesture.fist,
      TableGesture.clap => TableGesture.thumb,
      _ => gesture,
    };
    _later(
      Duration(milliseconds: 900 + random.nextInt(1500)),
      () => client.gesture(answer),
    );
  }

  /// Regarde ses cartes un instant, comme un vrai joueur ([lookChance]).
  void _maybeLook(Duration think) {
    if (random.nextDouble() >= lookChance) return;
    client.look(looking: true);
    _later(think * 0.7, () => client.look(looking: false));
  }

  void _onTable(TableStatePayload state, {required bool animate}) {
    if (!animate) ledger.snaps++;
    if (state.chipsAccounted != state.totalChips) {
      ledger.violation(
        '$name : jetons non conservés dans v${state.stateVersion}.',
      );
    }
    final mySeat = client.model.mySeat;
    final myId = client.model.playerId;
    final me = myId == null ? null : state.seatOf(myId);
    if (me != null && me.absent && !_sittingBack && random.nextDouble() < 0.5) {
      // « Je suis de retour » (une fois par absence).
      _sittingBack = client.sitBack();
      if (_sittingBack) ledger.countChaos('je suis de retour');
    } else if (me != null && !me.absent) {
      _sittingBack = false;
    }
    for (final e in state.events) {
      if (e.seat != mySeat) continue;
      if (e.type == TableEventType.timeout) {
        _timedOut.addAll(_answered.keys);
        _timedOut.addAll(_pastRequests.take(3));
        // La demande est terminée : son action invalide ne sera plus jugée.
        _expectations.removeWhere((x) => x.mandatory);
      }
      final acted = switch (e.type) {
        TableEventType.fold ||
        TableEventType.check ||
        TableEventType.call ||
        TableEventType.bet ||
        TableEventType.raise => e.data['auto'] != true,
        _ => false,
      };
      if (acted && _expectations.any((x) => x.mandatory)) {
        ledger.violation(
          '$name : une action invalide a été acceptée par l\'hôte.',
        );
        _expectations.removeWhere((x) => x.mandatory);
      }
    }
  }

  void _onError(ErrorPayload error) {
    final code = error.code;
    final requestId = error.requestId;
    if (requestId != null) {
      // Quelle que soit la raison du refus, l'hôte a traité notre envoi pour
      // cette demande : si elle est renvoyée (reprise après une pause,
      // action refusée), il faudra y répondre à nouveau.
      _rejected.add(requestId);
      _expectations.removeWhere(
        (x) =>
            x.mandatory && x.requestId == requestId && !x.codes.contains(code),
      );
    }
    if (code == ErrorCode.partieEnPause &&
        (client.model.table?.paused ?? false)) {
      ledger.countExpected(code.wire);
      return;
    }
    if (code == ErrorCode.tempsEcoule &&
        error.requestId != null &&
        _timedOut.contains(error.requestId)) {
      ledger.countExpected(code.wire);
      return;
    }
    for (final x in _expectations) {
      if (x.codes.contains(code) &&
          (x.requestId == null ||
              error.requestId == null ||
              x.requestId == error.requestId)) {
        _expectations.remove(x);
        ledger.countExpected(code.wire);
        return;
      }
    }
    ledger.violation(
      '$name : erreur inattendue ${code.wire} '
      '(${error.details ?? error.message}, demande ${error.requestId}).',
    );
  }

  void _onRequest(ActionRequestPayload request) {
    final id = request.requestId;
    final answeredOn = _answered[id];
    if (answeredOn == _epoch && !_rejected.remove(id)) {
      // Déjà répondu sur cette connexion (demande renvoyée pour la banque
      // de temps, par exemple) : la réponse est en route.
      return;
    }
    _answered[id] = _epoch;
    if (!_pastRequests.contains(id)) {
      _pastRequests.insert(0, id);
      if (_pastRequests.length > 8) _pastRequests.removeLast();
    }
    if (_answered.length > 64) {
      _answered.remove(_answered.keys.first);
    }

    // Chaos réseau : on agit sur la connexion plutôt que sur l'action.
    final roll = random.nextDouble();
    var threshold = chaos.disconnect;
    if (roll < threshold) {
      ledger.countChaos('coupure');
      client.debugDropConnection();
      return;
    }
    if (roll < (threshold += chaos.replay)) {
      if (client.debugReplayLastFrame()) {
        ledger.countChaos('rejeu');
        _expectations.add(_Expectation({ErrorCode.rejeuDetecte}));
      }
      return;
    }
    if (roll < (threshold += chaos.tamper)) {
      if (client.debugSendTampered()) {
        ledger.countChaos('altération');
        _expectations.add(_Expectation({ErrorCode.dechiffrementImpossible}));
      }
      return;
    }
    if (roll < (threshold += chaos.freeze)) {
      ledger.countChaos('gel');
      client.debugFreeze(freezeDuration);
      return;
    }

    final action = strategy.choose(request.options, random);
    final kind = _pickActionChaos();
    switch (kind) {
      case _ActionChaos.invalid:
        final invalid = _invalidAction(request.options);
        if (invalid == null) break;
        ledger.countChaos('action invalide');
        _expectations.add(
          _Expectation(
            {ErrorCode.actionInterdite, ErrorCode.montantInvalide},
            requestId: id,
            mandatory: true,
          ),
        );
        _send(request, invalid);
        return;
      case _ActionChaos.stale:
        if (_pastRequests.length < 2) break;
        ledger.countChaos('action périmée');
        final stale =
            _pastRequests[1 + random.nextInt(_pastRequests.length - 1)];
        _expectations.add(
          _Expectation({
            ErrorCode.actionPerimee,
            ErrorCode.tempsEcoule,
          }, requestId: stale),
        );
        client.sendAction(
          PlayerActionPayload.fromAction(
            requestId: stale,
            handNumber: request.handNumber,
            action: const PlayerAction.fold(),
          ),
        );
      case _ActionChaos.slow:
        ledger.countChaos('réponse lente');
        final factor = 0.6 + random.nextDouble() * 2.2;
        _expectations.add(
          _Expectation({
            ErrorCode.tempsEcoule,
            ErrorCode.actionPerimee,
            ErrorCode.partieEnPause,
          }, requestId: id),
        );
        _later(actionTimeout * factor, () => _send(request, action));
        return;
      case _ActionChaos.duplicate || _ActionChaos.none:
    }
    final duplicate = kind == _ActionChaos.duplicate;
    void respond() {
      // Toujours la demande en cours ? (sinon l'hôte est passé à autre
      // chose, par exemple après une pause).
      if (client.model.request?.requestId != id) return;
      _send(request, action);
      if (duplicate) {
        ledger.countChaos('action en double');
        _expectations.add(
          _Expectation({
            ErrorCode.actionPerimee,
            ErrorCode.tempsEcoule,
          }, requestId: id),
        );
        _send(request, action);
      }
    }

    final think = thinkTime.inMicroseconds == 0
        ? Duration.zero
        : Duration(microseconds: random.nextInt(thinkTime.inMicroseconds));
    _maybeLook(think);
    _later(think, respond);
  }

  _ActionChaos _pickActionChaos() {
    var roll = random.nextDouble();
    for (final (kind, p) in [
      (_ActionChaos.invalid, chaos.invalidAction),
      (_ActionChaos.stale, chaos.staleAction),
      (_ActionChaos.slow, chaos.slowResponse),
      (_ActionChaos.duplicate, chaos.duplicateAction),
    ]) {
      if (roll < p) return kind;
      roll -= p;
    }
    return _ActionChaos.none;
  }

  void _send(ActionRequestPayload request, PlayerAction action) {
    if (_stopped) return;
    // Réponse proche de l'échéance : un refus pour retard est possible.
    if (client.remainingMs(request.deadline) < 30) {
      _expectations.add(
        _Expectation({
          ErrorCode.tempsEcoule,
          ErrorCode.actionPerimee,
        }, requestId: request.requestId),
      );
    }
    client.sendAction(
      PlayerActionPayload.fromAction(
        requestId: request.requestId,
        handNumber: request.handNumber,
        action: action,
      ),
    );
  }

  /// Une action que l'hôte doit refuser, ou `null` s'il n'y en a pas.
  PlayerAction? _invalidAction(ActionOptions o) {
    final candidates = <PlayerAction>[
      if (!o.canCheck) const PlayerAction.check(),
      if (o.canCheck) const PlayerAction.call(),
      if (o.canRaise) PlayerAction.bet(o.minRaiseTo),
      if (o.canBet) PlayerAction.raise(o.minRaiseTo),
      if ((o.canBet || o.canRaise) && o.minRaiseTo - o.chipUnit > o.currentBet)
        PlayerAction.of(
          o.canBet ? ActionKind.bet : ActionKind.raise,
          o.minRaiseTo - o.chipUnit,
        ),
      if (o.canBet || o.canRaise)
        PlayerAction.of(
          o.canBet ? ActionKind.bet : ActionKind.raise,
          o.allInTo + o.chipUnit,
        ),
      if (o.canBet || o.canRaise) PlayerAction.of(ActionKind.raise),
    ];
    if (candidates.isEmpty) return null;
    return candidates[random.nextInt(candidates.length)];
  }

  void _later(Duration delay, void Function() action) {
    if (delay == Duration.zero) {
      scheduleMicrotask(() {
        if (!_stopped) action();
      });
    } else {
      _clock.schedule(delay, () {
        if (!_stopped) action();
      });
    }
  }
}
