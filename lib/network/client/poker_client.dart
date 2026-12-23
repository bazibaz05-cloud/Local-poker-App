import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../crypto/fingerprint.dart';
import '../crypto/key_exchange.dart';
import '../crypto/secure_channel.dart';
import '../protocol/constants.dart';
import '../protocol/error_code.dart';
import '../protocol/frame.dart';
import '../protocol/game_payloads.dart';
import '../protocol/join_info.dart';
import '../protocol/message.dart';
import '../protocol/message_type.dart';
import '../protocol/player_style.dart';
import '../protocol/session_payloads.dart';
import '../util/clock.dart';
import '../util/json_fields.dart';
import 'client_table_model.dart';
import 'client_timings.dart';
import 'clock_sync.dart';
import 'wire_socket.dart';

/// État de la connexion du client.
enum ConnectionStatus {
  /// Rien n'est lancé.
  idle('Non connecté'),

  /// Première connexion en cours.
  connecting('Connexion…'),

  /// Connecté et accueilli par l'hôte.
  connected('Connecté'),

  /// Connexion perdue, nouvelles tentatives en cours.
  reconnecting('Reconnexion…'),

  /// Abandon : erreur définitive ou hôte injoignable trop longtemps.
  failed('Connexion perdue'),

  /// Fermée volontairement.
  closed('Déconnecté');

  const ConnectionStatus(this.labelFr);

  /// Libellé pour l'interface.
  final String labelFr;
}

/// Étape de la connexion en cours, pour l'écran « Connexion ».
enum ConnectionStage {
  /// Pas de tentative en cours.
  idle,

  /// Ouverture du socket vers l'hôte.
  opening,

  /// Clé de l'hôte vérifiée, poignée de main et entrée en cours.
  securing,

  /// `JOIN_ACK` reçu.
  joined,
}

/// Échec de connexion, avec un message pour l'utilisateur.
final class ClientFailure implements Exception {
  /// Crée l'échec.
  const ClientFailure(this.message, {this.code});

  /// Message en français.
  final String message;

  /// Code d'erreur de l'hôte, s'il y en a un.
  final ErrorCode? code;

  @override
  String toString() => 'ClientFailure(${code?.wire}): $message';
}

/// Hôte à joindre et moyen de vérifier son identité : sa clé publique (QR
/// code) ou le code de vérification de 8 caractères (saisie manuelle).
final class HostTarget {
  /// Crée la cible.
  HostTarget({
    required this.host,
    required this.port,
    this.tableId,
    List<int>? hostPublicKey,
    this.verificationCode,
  }) : hostPublicKey = hostPublicKey == null
           ? null
           : Uint8List.fromList(hostPublicKey) {
    if (this.hostPublicKey == null && verificationCode == null) {
      throw ArgumentError(
        "Il faut la clé de l'hôte ou le code de vérification.",
      );
    }
  }

  /// Cible lue dans un QR code.
  factory HostTarget.fromJoinInfo(JoinInfo info) => HostTarget(
    host: info.ip,
    port: info.port,
    tableId: info.tableId,
    hostPublicKey: info.hostPublicKey,
  );

  /// Adresse IP (ou nom) de l'hôte.
  final String host;

  /// Port de l'hôte.
  final int port;

  /// Table attendue, si elle est connue.
  final String? tableId;

  /// Clé publique attendue (QR code).
  final Uint8List? hostPublicKey;

  /// Code de vérification saisi (à défaut de clé).
  final String? verificationCode;

  /// Adresse WebSocket.
  Uri get uri => Uri(scheme: 'ws', host: host, port: port, path: webSocketPath);
}

/// Session gardée pour se reconnecter (et pour « Reprendre la partie »).
final class SavedSession {
  /// Crée la session.
  SavedSession({
    required this.host,
    required this.port,
    required this.tableId,
    required List<int> hostPublicKey,
    required this.playerId,
    required this.playerToken,
    required this.pseudo,
  }) : hostPublicKey = Uint8List.fromList(hostPublicKey);

  /// Lit une session enregistrée.
  factory SavedSession.fromJson(JsonMap json) => SavedSession(
    host: json.reqString('host', maxLength: 64),
    port: json.reqInt('port', min: 1, max: 65535),
    tableId: json.reqString('tableId', maxLength: 16),
    hostPublicKey: decodeBase64Url(json.reqString('hostPubKey', maxLength: 64)),
    playerId: json.reqString('playerId', maxLength: 16),
    playerToken: json.reqString('playerToken', maxLength: 64),
    pseudo: json.reqString('pseudo', maxLength: 64),
  );

  /// Adresse de l'hôte.
  final String host;

  /// Port de l'hôte.
  final int port;

  /// Table.
  final String tableId;

  /// Clé publique de la table.
  final Uint8List hostPublicKey;

  /// Identifiant du joueur.
  final String playerId;

  /// Jeton secret de reconnexion.
  final String playerToken;

  /// Pseudo du joueur.
  final String pseudo;

  /// Cible correspondante.
  HostTarget get target => HostTarget(
    host: host,
    port: port,
    tableId: tableId,
    hostPublicKey: hostPublicKey,
  );

  /// Représentation JSON (à stocker sur le téléphone).
  JsonMap toJson() => {
    'host': host,
    'port': port,
    'tableId': tableId,
    'hostPubKey': encodeBase64Url(hostPublicKey),
    'playerId': playerId,
    'playerToken': playerToken,
    'pseudo': pseudo,
  };
}

/// Événement émis par le client.
sealed class ClientEvent {
  const ClientEvent();
}

/// L'état de la connexion a changé.
final class StatusChanged extends ClientEvent {
  /// Crée l'événement.
  const StatusChanged(this.status, [this.failure]);

  /// Nouvel état.
  final ConnectionStatus status;

  /// Cause de l'échec, pour [ConnectionStatus.failed].
  final ClientFailure? failure;
}

/// Changement d'étape de connexion.
final class StageChanged extends ClientEvent {
  /// Crée l'événement.
  const StageChanged(this.stage);

  /// Nouvelle étape.
  final ConnectionStage stage;
}

/// Une action a été envoyée : la demande en cours est effacée du modèle.
final class ActionSent extends ClientEvent {
  /// Crée l'événement.
  const ActionSent(this.action);

  /// Action envoyée.
  final PlayerActionPayload action;
}

/// Un message de l'hôte a été appliqué au modèle.
final class MessageReceived extends ClientEvent {
  /// Crée l'événement.
  const MessageReceived(this.change);

  /// Changement appliqué.
  final ModelChange change;
}

enum _AttemptState { awaitingHello, handshaking, awaitingAck, open }

/// Une tentative de connexion (un socket).
final class _Attempt {
  _Attempt({required this.reconnect});

  final bool reconnect;
  _AttemptState state = _AttemptState.awaitingHello;
  WireSocket? socket;
  StreamSubscription<Object?>? subscription;
  ScheduledTask? handshakeTimer;
  SecureChannel? channel;
  Uint8List? hostPublicKey;
  String? tableId;
  String? lastFrame;
  bool frozen = false;

  /// Arrête l'écoute du socket et le ferme.
  Future<void> shutdown(int code) async {
    handshakeTimer?.cancel();
    final cancelled = subscription?.cancel();
    subscription = null;
    await cancelled;
    await socket?.close(code);
  }
}

/// Client d'une table : connexion chiffrée à l'hôte, battement de cœur,
/// synchronisation d'horloge et reconnexion automatique.
///
/// En Dart pur : il sert à l'application comme aux bots de la simulation.
final class PokerClient {
  /// Crée un client.
  PokerClient({
    Clock? clock,
    this.timings = const ClientTimings(),
    WireConnector? connector,
    this.onLog,
  }) : _clock = clock ?? SystemClock(),
       _connector = connector ?? connectWebSocket;

  /// Délais du client.
  final ClientTimings timings;

  /// Journal (débogage).
  final void Function(String message)? onLog;

  final Clock _clock;
  final WireConnector _connector;

  /// Ce que le client sait de la table.
  final ClientTableModel model = ClientTableModel();

  /// Synchronisation avec l'horloge de l'hôte.
  final ClockSync clockSync = ClockSync();

  final StreamController<ClientEvent> _events =
      StreamController<ClientEvent>.broadcast();

  ConnectionStatus _status = ConnectionStatus.idle;
  ConnectionStage _stage = ConnectionStage.idle;
  ClientFailure? _failure;
  HostTarget? _target;
  SavedSession? _session;
  String? _pseudo;
  _Attempt? _current;
  ScheduledTask? _pingTask;
  ScheduledTask? _watchdogTask;
  ScheduledTask? _retryTask;
  Completer<JoinAckPayload>? _joining;
  ClientFailure? _fatal;
  bool _closedByUser = false;
  int _retryCount = 0;
  int? _lostAt;
  int _lastReceivedAt = 0;

  /// Nombre de reconnexions réussies.
  int reconnections = 0;

  /// Événements (état de la connexion et messages appliqués).
  Stream<ClientEvent> get events => _events.stream;

  /// État de la connexion.
  ConnectionStatus get status => _status;

  /// Étape de la tentative de connexion en cours.
  ConnectionStage get stage => _stage;

  /// Cause du dernier échec.
  ClientFailure? get failure => _failure;

  /// Session en cours (après `JOIN_ACK`), à enregistrer pour reprendre.
  SavedSession? get session => _session;

  /// Heure de l'hôte estimée maintenant.
  int get hostNow => clockSync.hostTimeAt(_clock.nowMs());

  /// Temps restant avant [hostDeadline], vu de ce téléphone.
  int remainingMs(int hostDeadline) =>
      clockSync.remainingMs(hostDeadline, _clock.nowMs());

  // ---------------------------------------------------------------------------
  // Commandes
  // ---------------------------------------------------------------------------

  /// Rejoint la table [target] sous le pseudo [pseudo]. Le futur se termine
  /// à la réception de `JOIN_ACK`, ou échoue avec une [ClientFailure].
  Future<JoinAckPayload> join(HostTarget target, String pseudo) {
    _prepare(target);
    _pseudo = pseudo;
    _session = null;
    final joining = _joining = Completer<JoinAckPayload>();
    unawaited(_connect(reconnect: false));
    return joining.future;
  }

  /// Reprend une session enregistrée (`RECONNECT`).
  Future<JoinAckPayload> resume(SavedSession session) {
    _prepare(session.target);
    _pseudo = session.pseudo;
    _session = session;
    final joining = _joining = Completer<JoinAckPayload>();
    unawaited(_connect(reconnect: true));
    return joining.future;
  }

  /// Envoie une action en réponse à une demande. Renvoie faux si le client
  /// n'est pas connecté.
  bool sendAction(PlayerActionPayload action) {
    final sent = _sendMessage(MessageType.playerAction, action.toJson());
    if (sent) {
      model.clearRequest();
      _emit(ActionSent(action));
    }
    return sent;
  }

  /// « Je suis de retour ».
  bool sitBack() => _sendMessage(MessageType.sitBack, const {});

  /// Vrai si l'hôte comprend [look] et [showHand] (hôte à jour).
  bool get signals => model.joinAck?.signals ?? false;

  /// Signale que je regarde mes cartes, ou que j'arrête.
  bool look({required bool looking}) =>
      signals &&
      _sendMessage(MessageType.look, LookPayload(looking: looking).toJson());

  /// Montre un geste à toute la table (hôte à jour seulement).
  bool gesture(TableGesture gesture) =>
      (model.joinAck?.gestures ?? false) &&
      _sendMessage(
        MessageType.gesture,
        GesturePayload(gesture: gesture).toJson(),
      );

  /// Mon apparence, `null` pour celle de mon siège. L'hôte la reçoit tout de
  /// suite, et à chaque connexion.
  PlayerStyle? get style => _style;
  PlayerStyle? _style;
  set style(PlayerStyle? value) {
    if (value == _style) return;
    _style = value;
    _sendStyle();
  }

  void _sendStyle() {
    if (!(model.joinAck?.styles ?? false)) return;
    _sendMessage(MessageType.setStyle, SetStylePayload(style: _style).toJson());
  }

  /// Montre mes cartes après la main [handNumber].
  bool showHand(int handNumber) =>
      signals &&
      _sendMessage(
        MessageType.showHand,
        ShowHandPayload(handNumber: handNumber).toJson(),
      );

  /// Vrai si l'hôte comprend [askRebuy] (hôte à jour).
  bool get rebuys => model.joinAck?.rebuys ?? false;

  /// Éliminé, je demande une nouvelle chance à l'hôte.
  bool askRebuy() => rebuys && _sendMessage(MessageType.askRebuy, const {});

  /// Reconnexion immédiate (retour de l'appli au premier plan, ou bouton
  /// « Réessayer » après un abandon).
  void retryNow() {
    if (_closedByUser || _session == null || _fatal != null) return;
    if (_status == ConnectionStatus.reconnecting && _retryTask != null) {
      _retryTask!.cancel();
      _retryTask = null;
      unawaited(_connect(reconnect: true));
    } else if (_status == ConnectionStatus.failed) {
      _retryCount = 0;
      _lostAt = null;
      unawaited(_connect(reconnect: true));
    }
  }

  /// Retour de l'appli au premier plan. Une connexion perdue est relancée
  /// tout de suite. Une connexion encore « ouverte » mais silencieuse depuis
  /// plus de deux battements (appli suspendue en arrière-plan) est coupée et
  /// relancée sans attendre le chien de garde ; sinon, un battement vérifie
  /// qu'elle répond.
  void onForeground() {
    final attempt = _current;
    if (_status == ConnectionStatus.connected && attempt != null) {
      final silence = _clock.nowMs() - _lastReceivedAt;
      if (silence > timings.pingInterval.inMilliseconds * 2) {
        _drop(attempt, 'Hôte silencieux au retour au premier plan.');
      } else {
        _sendPing(attempt);
      }
      return;
    }
    retryNow();
  }

  /// Quitte la table volontairement (`LEAVE`), puis ferme.
  Future<void> leave() async {
    _sendMessage(MessageType.leave, const {});
    await close();
  }

  /// Ferme le client.
  Future<void> close() async {
    _closedByUser = true;
    _retryTask?.cancel();
    _retryTask = null;
    final attempt = _current;
    _current = null;
    _stopHeartbeat();
    if (attempt != null) await _shutdown(attempt, CloseCodes.normal);
    _setStatus(ConnectionStatus.closed);
    _joining?.completeError(const ClientFailure('Connexion fermée.'));
    _joining = null;
    if (!_events.isClosed) await _events.close();
  }

  // ---------------------------------------------------------------------------
  // Outils de la simulation (mode chaos)
  // ---------------------------------------------------------------------------

  /// Coupe brutalement la connexion, comme une perte de réseau.
  void debugDropConnection() {
    final attempt = _current;
    if (attempt != null) _drop(attempt, 'coupure simulée');
  }

  /// Renvoie la dernière trame envoyée, telle quelle (tentative de rejeu).
  bool debugReplayLastFrame() {
    final attempt = _current;
    final frame = attempt?.lastFrame;
    if (attempt == null ||
        frame == null ||
        attempt.state != _AttemptState.open) {
      return false;
    }
    attempt.socket!.send(frame);
    return true;
  }

  /// Envoie un `PING` dont le texte chiffré a été altéré.
  bool debugSendTampered() {
    final attempt = _current;
    final channel = attempt?.channel;
    if (attempt == null ||
        channel == null ||
        attempt.state != _AttemptState.open) {
      return false;
    }
    final frame = channel.seal(
      MessageType.ping,
      jsonEncode(PingPayload(t0: _clock.nowMs()).toJson()),
    );
    frame.ciphertext[0] ^= 0x01;
    attempt.socket!.send(frame.encode());
    return true;
  }

  /// Fige le client pendant [duration] : il n'envoie plus rien et ignore ce
  /// qu'il reçoit (application gelée).
  void debugFreeze(Duration duration) {
    final attempt = _current;
    if (attempt == null) return;
    attempt.frozen = true;
    _clock.schedule(duration, () => attempt.frozen = false);
  }

  // ---------------------------------------------------------------------------
  // Connexion
  // ---------------------------------------------------------------------------

  void _prepare(HostTarget target) {
    if (_status == ConnectionStatus.connecting ||
        _status == ConnectionStatus.connected ||
        _status == ConnectionStatus.reconnecting) {
      throw StateError('Client déjà connecté.');
    }
    _target = target;
    _fatal = null;
    _failure = null;
    _closedByUser = false;
    _retryCount = 0;
    _lostAt = null;
    model.reset();
    clockSync.reset();
  }

  Future<void> _connect({required bool reconnect}) async {
    final target = _target!;
    final attempt = _Attempt(reconnect: reconnect);
    _current = attempt;
    _setStage(ConnectionStage.opening);
    _setStatus(
      reconnect && _session != null && _joining == null
          ? ConnectionStatus.reconnecting
          : ConnectionStatus.connecting,
    );
    final WireSocket socket;
    try {
      socket = await _connector(target.uri, timings.connectTimeout);
    } on Object catch (e) {
      _log('Échec de connexion : $e');
      _lost(attempt, "Impossible de joindre l'hôte.");
      return;
    }
    if (_current != attempt || _closedByUser) {
      await socket.close(CloseCodes.normal);
      return;
    }
    attempt.socket = socket;
    _lastReceivedAt = _clock.nowMs();
    attempt.subscription = socket.frames.listen(
      (data) => _onFrame(attempt, data),
      onDone: () => _lost(attempt, "L'hôte a fermé la connexion."),
      onError: (Object e) => _lost(attempt, 'Erreur réseau : $e'),
      cancelOnError: true,
    );
    attempt.handshakeTimer = _clock.schedule(timings.handshakeTimeout, () {
      if (attempt.state != _AttemptState.open) {
        _drop(attempt, "L'hôte ne répond pas.");
      }
    });
  }

  void _onFrame(_Attempt attempt, Object? data) {
    if (_current != attempt || attempt.frozen) return;
    _lastReceivedAt = _clock.nowMs();
    final Frame frame;
    try {
      frame = decodeFrame(data);
    } on FrameException catch (e) {
      if (e.code == ErrorCode.versionIncompatible) {
        _fatalFailure(
          attempt,
          ClientFailure(
            'Cette table utilise une autre version de Poker Local. Mettez à '
            "jour l'application sur tous les téléphones.",
            code: e.code,
          ),
        );
      } else {
        _drop(attempt, "Trame invalide reçue de l'hôte.");
      }
      return;
    }
    try {
      if (frame is ClearFrame) {
        if (frame.type == MessageType.hello &&
            attempt.state == _AttemptState.awaitingHello) {
          unawaited(_onHello(attempt, HelloPayload.fromJson(frame.payload)));
        } else if (frame.type == MessageType.error) {
          _onError(attempt, ErrorPayload.fromJson(frame.payload));
        } else {
          _drop(attempt, 'Message inattendu.');
        }
        return;
      }
      final channel = attempt.channel;
      if (channel == null) {
        _drop(attempt, 'Message chiffré inattendu.');
        return;
      }
      _onMessage(attempt, channel.open(frame as SealedFrame));
    } on ChannelException catch (e) {
      _log('Trame refusée : $e');
      _drop(attempt, "Message invalide reçu de l'hôte.");
    } on FormatException catch (e) {
      _log('Contenu invalide : ${e.message}');
    }
  }

  Future<void> _onHello(_Attempt attempt, HelloPayload hello) async {
    final target = _target!;
    if (!hello.accepts(protocolVersion)) {
      _fatalFailure(
        attempt,
        ClientFailure(
          'Cette table utilise une autre version de Poker Local '
          '(v${hello.maxVersion}). Mettez à jour l\'application sur tous '
          'les téléphones.',
          code: ErrorCode.versionIncompatible,
        ),
      );
      return;
    }
    final expectedTable = _session?.tableId ?? target.tableId;
    if (expectedTable != null && hello.tableId != expectedTable) {
      _fatalFailure(
        attempt,
        const ClientFailure(
          "Ce n'est pas la bonne table.",
          code: ErrorCode.tableInconnue,
        ),
      );
      return;
    }
    final expectedKey = _session?.hostPublicKey ?? target.hostPublicKey;
    final keyOk = expectedKey != null
        ? constantTimeEquals(expectedKey, hello.hostPublicKey)
        : verificationCodeMatches(
            target.verificationCode!,
            hello.hostPublicKey,
            hello.tableId,
          );
    if (!keyOk) {
      _fatalFailure(
        attempt,
        ClientFailure(
          expectedKey != null
              ? "La clé de l'hôte ne correspond pas : connexion refusée."
              : 'Le code de vérification ne correspond pas à cette table.',
          code: ErrorCode.dechiffrementImpossible,
        ),
      );
      return;
    }
    attempt
      ..state = _AttemptState.handshaking
      ..hostPublicKey = hello.hostPublicKey
      ..tableId = hello.tableId;
    final ClientHandshake handshake;
    try {
      handshake = await ClientHandshake.start(
        hostPublicKey: hello.hostPublicKey,
        tableId: hello.tableId,
      );
    } on CryptoFailure catch (e) {
      _fatalFailure(
        attempt,
        ClientFailure("Clé de l'hôte invalide : ${e.message}"),
      );
      return;
    }
    if (_current != attempt) return;
    attempt
      ..channel = handshake.channel
      ..state = _AttemptState.awaitingAck;
    final session = _session;
    final (type, payload) = attempt.reconnect && session != null
        ? (
            MessageType.reconnect,
            ReconnectPayload(
              playerToken: session.playerToken,
              lastStateVersion: model.lastStateVersion,
            ).toJson(),
          )
        : (MessageType.join, JoinPayload(pseudo: _pseudo ?? '').toJson());
    _setStage(ConnectionStage.securing);
    _sendRaw(
      attempt,
      handshake.channel
          .seal(
            type,
            jsonEncode(payload),
            clientPublicKey: handshake.clientPublicKey,
          )
          .encode(),
    );
  }

  void _onMessage(_Attempt attempt, ProtocolMessage message) {
    switch (message.type) {
      case MessageType.pong:
        final pong = PongPayload.fromJson(message.payload);
        clockSync.addSample(
          t0: pong.t0,
          t1: _clock.nowMs(),
          hostTime: pong.hostTime,
        );
        return;
      case MessageType.error:
        _onError(attempt, ErrorPayload.fromJson(message.payload));
        return;
      case MessageType.joinAck:
        final change = model.apply(message)!;
        _onJoined(attempt, change.payload as JoinAckPayload);
        _emit(MessageReceived(change));
        return;
      default:
        final change = model.apply(message);
        if (change != null) _emit(MessageReceived(change));
    }
  }

  void _onJoined(_Attempt attempt, JoinAckPayload ack) {
    final target = _target!;
    attempt.state = _AttemptState.open;
    attempt.handshakeTimer?.cancel();
    _session = SavedSession(
      host: target.host,
      port: target.port,
      tableId: attempt.tableId!,
      hostPublicKey: attempt.hostPublicKey!,
      playerId: ack.playerId,
      playerToken: ack.playerToken,
      pseudo: _pseudo ?? _session?.pseudo ?? '',
    );
    if (ack.reconnected && _joining == null) reconnections++;
    _retryCount = 0;
    _lostAt = null;
    _startHeartbeat(attempt);
    _setStage(ConnectionStage.joined);
    _setStatus(ConnectionStatus.connected);
    // Au retour, l'hôte peut avoir gardé un ancien choix.
    if (_style != null || ack.reconnected) _sendStyle();
    _joining?.complete(ack);
    _joining = null;
  }

  void _onError(_Attempt attempt, ErrorPayload error) {
    model.lastError = error;
    _emit(MessageReceived(ModelChange(MessageType.error, error)));
    if (error.fatal && error.code.endsSession) {
      _fatal = ClientFailure(error.message, code: error.code);
    }
  }

  // ---------------------------------------------------------------------------
  // Battement de cœur et silence
  // ---------------------------------------------------------------------------

  void _startHeartbeat(_Attempt attempt) {
    _stopHeartbeat();
    _sendPing(attempt);
    _pingTask = _clock.every(timings.pingInterval, () => _sendPing(attempt));
    _watchdogTask = _clock.every(timings.watchdogInterval, () {
      if (_current != attempt) return;
      final silence = _clock.nowMs() - _lastReceivedAt;
      if (silence > timings.silenceTimeout.inMilliseconds) {
        _drop(attempt, "L'hôte ne répond plus.");
      }
    });
  }

  void _stopHeartbeat() {
    _pingTask?.cancel();
    _pingTask = null;
    _watchdogTask?.cancel();
    _watchdogTask = null;
  }

  void _sendPing(_Attempt attempt) {
    if (_current != attempt) return;
    _sendMessage(MessageType.ping, PingPayload(t0: _clock.nowMs()).toJson());
  }

  // ---------------------------------------------------------------------------
  // Envoi, perte de connexion, reconnexion
  // ---------------------------------------------------------------------------

  bool _sendMessage(MessageType type, JsonMap payload) {
    final attempt = _current;
    final channel = attempt?.channel;
    if (attempt == null ||
        channel == null ||
        attempt.state != _AttemptState.open ||
        attempt.frozen) {
      return false;
    }
    _sendRaw(attempt, channel.seal(type, jsonEncode(payload)).encode());
    return true;
  }

  void _sendRaw(_Attempt attempt, String text) {
    attempt.socket?.send(text);
    attempt.lastFrame = text;
  }

  /// Ferme le socket de la tentative et la traite comme perdue.
  void _drop(_Attempt attempt, String reason) {
    if (_current != attempt) return;
    unawaited(_shutdown(attempt, CloseCodes.normal));
    _lost(attempt, reason);
  }

  void _fatalFailure(_Attempt attempt, ClientFailure failure) {
    _fatal = failure;
    _drop(attempt, failure.message);
  }

  Future<void> _shutdown(_Attempt attempt, int code) => attempt.shutdown(code);

  void _lost(_Attempt attempt, String reason) {
    if (_current != attempt) return;
    _current = null;
    _stopHeartbeat();
    _setStage(ConnectionStage.idle);
    attempt.handshakeTimer?.cancel();
    final closeCode = attempt.socket?.closeCode;
    unawaited(_shutdown(attempt, CloseCodes.normal));
    _log('Connexion perdue : $reason (code $closeCode)');
    if (closeCode == CloseCodes.replaced) {
      _fatal ??= const ClientFailure(
        'Votre place a été reprise depuis une autre connexion.',
      );
    } else if (closeCode == CloseCodes.refused ||
        closeCode == CloseCodes.versionIncompatible) {
      _fatal ??= const ClientFailure("Connexion refusée par l'hôte.");
    }
    if (_closedByUser) {
      _setStatus(ConnectionStatus.closed);
      return;
    }
    final fatal = _fatal;
    if (fatal != null) {
      _fail(fatal);
      return;
    }
    if (_session == null) {
      _fail(ClientFailure('Impossible de rejoindre la table. $reason'));
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    final now = _clock.nowMs();
    final lostAt = _lostAt ??= now;
    final delay = timings.reconnect.delayBefore(
      _retryCount,
      Duration(milliseconds: now - lostAt),
    );
    if (delay == null) {
      _fail(const ClientFailure("L'hôte ne répond plus depuis 2 minutes."));
      return;
    }
    _setStatus(ConnectionStatus.reconnecting);
    _retryTask = _clock.schedule(delay, () {
      _retryTask = null;
      _retryCount++;
      if (!_closedByUser) unawaited(_connect(reconnect: true));
    });
  }

  void _fail(ClientFailure failure) {
    _failure = failure;
    _setStatus(ConnectionStatus.failed);
    _joining?.completeError(failure);
    _joining = null;
  }

  void _setStatus(ConnectionStatus status) {
    if (_status == status) return;
    _status = status;
    _emit(
      StatusChanged(
        status,
        status == ConnectionStatus.failed ? _failure : null,
      ),
    );
  }

  void _setStage(ConnectionStage stage) {
    if (_stage == stage) return;
    _stage = stage;
    _emit(StageChanged(stage));
  }

  void _emit(ClientEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _log(String message) => onLog?.call(message);
}
