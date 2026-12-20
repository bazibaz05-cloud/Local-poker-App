import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../crypto/bytes.dart';
import '../crypto/key_exchange.dart';
import '../crypto/secure_channel.dart';
import '../protocol/constants.dart';
import '../protocol/error_code.dart';
import '../protocol/frame.dart';
import '../protocol/message.dart';
import '../protocol/message_type.dart';
import '../protocol/session_payloads.dart';
import '../util/clock.dart';
import 'table_host.dart';

/// Aucun port libre pour démarrer le serveur.
final class ServerStartException implements Exception {
  /// Crée l'erreur.
  const ServerStartException(this.message);

  /// Message pour l'interface.
  final String message;

  @override
  String toString() => 'ServerStartException: $message';
}

/// Serveur WebSocket de l'hôte (`dart:io` : `HttpServer` et
/// `WebSocketTransformer`).
///
/// Il s'occupe du transport et du chiffrement ; toute la logique de jeu est
/// dans [TableHost].
final class PokerServer {
  /// Crée le serveur d'une table, avec la paire de clés de la table.
  PokerServer({required this.host, required this.identity, Clock? clock})
    : _clock = clock ?? SystemClock();

  /// Table servie.
  final TableHost host;

  /// Paire de clés X25519 de la table (sa clé publique est dans le QR).
  final X25519KeyPair identity;

  final Clock _clock;
  HttpServer? _server;
  final Set<String> _seenClientKeys = {};
  final Set<_ServerConnection> _connections = {};

  /// Port d'écoute, une fois le serveur démarré.
  int? get port => _server?.port;

  /// Nombre de connexions WebSocket ouvertes.
  int get connectionCount => _connections.length;

  /// Démarre le serveur sur [address], en essayant [port] puis
  /// [fallback]. Renvoie le port utilisé (0 donne un port libre au hasard,
  /// utile pour les tests et la simulation).
  Future<int> start({
    Object? address,
    int port = defaultPort,
    List<int> fallback = fallbackPorts,
  }) async {
    if (_server != null) throw StateError('Serveur déjà démarré.');
    final bindAddress = address ?? InternetAddress.anyIPv4;
    for (final candidate in [port, ...fallback]) {
      try {
        final server = await HttpServer.bind(bindAddress, candidate);
        _server = server;
        server.listen((request) => unawaited(_onRequest(request)));
        return server.port;
      } on SocketException {
        continue;
      }
    }
    throw ServerStartException(
      'Aucun port libre parmi ${[port, ...fallback].join(', ')}.',
    );
  }

  /// Arrête le serveur et ferme toutes les connexions.
  Future<void> stop() async {
    for (final c in _connections.toList()) {
      c.close(CloseCodes.goingAway, 'Table fermée');
    }
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _onRequest(HttpRequest request) async {
    if (request.uri.path != webSocketPath ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..write('Poker Local');
      await request.response.close();
      return;
    }
    try {
      // Le socket est fermé par la connexion elle-même (close / _onDone).
      _connections.add(
        _ServerConnection(
          this,
          await WebSocketTransformer.upgrade(
            request,
            compression: CompressionOptions.compressionOff,
          ),
        ),
      );
    } on WebSocketException {
      return;
    }
  }
}

enum _State { handshaking, open, closed }

/// Une connexion WebSocket côté hôte.
final class _ServerConnection implements HostLink {
  _ServerConnection(this._server, this._socket) {
    _subscription = _socket.listen(
      _onData,
      onDone: _onDone,
      onError: (Object _) => _onDone(),
      cancelOnError: true,
    );
    final hello = HelloPayload(
      tableId: _host.tableId,
      hostPublicKey: _server.identity.publicKey,
    );
    _socket.add(
      ClearFrame(
        version: protocolVersion,
        tableId: _host.tableId,
        seq: 0,
        type: MessageType.hello,
        payload: hello.toJson(),
      ).encode(),
    );
    _handshakeTimer = _server._clock.schedule(
      _host.timings.handshakeTimeout,
      () {
        if (_state == _State.handshaking) {
          close(CloseCodes.silent, 'Poignée de main trop lente');
        }
      },
    );
  }

  final PokerServer _server;
  final WebSocket _socket;
  late final StreamSubscription<dynamic> _subscription;
  late final ScheduledTask _handshakeTimer;
  _State _state = _State.handshaking;
  SecureChannel? _channel;

  TableHost get _host => _server.host;

  @override
  void send(MessageType type, String payloadJson) {
    final channel = _channel;
    if (_state != _State.open || channel == null) return;
    _socket.add(channel.seal(type, payloadJson).encode());
  }

  @override
  void close(int code, String reason) {
    if (_state == _State.closed) return;
    final wasOpen = _state == _State.open;
    _state = _State.closed;
    _handshakeTimer.cancel();
    unawaited(_socket.close(code, reason));
    _server._connections.remove(this);
    if (wasOpen) _host.detach(this);
  }

  void _onDone() {
    if (_state == _State.closed) return;
    final wasOpen = _state == _State.open;
    _state = _State.closed;
    _handshakeTimer.cancel();
    unawaited(_subscription.cancel());
    _server._connections.remove(this);
    if (wasOpen) _host.detach(this);
  }

  void _onData(Object? data) {
    if (_state == _State.closed) return;
    final Frame frame;
    try {
      frame = decodeFrame(data);
    } on FrameException catch (e) {
      _fail(e.code, e.detail, peerVersion: e.peerVersion);
      return;
    }
    if (_state == _State.handshaking) {
      _handshake(frame);
      return;
    }
    if (frame is! SealedFrame || frame.clientPublicKey != null) {
      _fail(ErrorCode.trameInvalide, 'trame inattendue');
      return;
    }
    try {
      _host.handle(this, _channel!.open(frame));
    } on ChannelException catch (e) {
      _fail(e.code, e.detail);
    }
  }

  void _handshake(Frame frame) {
    final cpk = frame is SealedFrame ? frame.clientPublicKey : null;
    if (frame is! SealedFrame || cpk == null) {
      _fail(ErrorCode.trameInvalide, 'première trame sans clé client');
      return;
    }
    if (frame.tableId != _host.tableId) {
      _fail(ErrorCode.tableInconnue, 'table ${frame.tableId}');
      return;
    }
    // Une clé éphémère ne sert qu'une fois : rejouer une connexion
    // enregistrée est impossible.
    if (!_server._seenClientKeys.add(encodeBase64Url(cpk))) {
      _fail(ErrorCode.rejeuDetecte, 'clé client déjà utilisée');
      return;
    }
    final SecureChannel channel;
    try {
      final secret = _server.identity.sharedSecret(cpk);
      channel = SecureChannel(
        keys: SessionKeys.derive(
          sharedSecret: secret,
          tableId: _host.tableId,
          clientPublicKey: cpk,
          hostPublicKey: _server.identity.publicKey,
        ),
        role: ChannelRole.host,
        tableId: _host.tableId,
      );
    } on CryptoFailure catch (e) {
      _fail(ErrorCode.dechiffrementImpossible, e.message);
      return;
    }
    final ProtocolMessage message;
    try {
      message = channel.open(frame);
    } on ChannelException catch (e) {
      _fail(e.code, e.detail);
      return;
    }
    if (message.type != MessageType.join &&
        message.type != MessageType.reconnect) {
      _fail(ErrorCode.trameInvalide, 'JOIN ou RECONNECT attendu');
      return;
    }
    _channel = channel;
    _state = _State.open;
    _handshakeTimer.cancel();
    _host
      ..attach(this)
      ..handle(this, message);
  }

  /// Refuse la connexion : `ERROR` (en clair pendant la poignée de main,
  /// chiffré ensuite), puis fermeture.
  void _fail(ErrorCode code, String detail, {int? peerVersion}) {
    final message = code == ErrorCode.versionIncompatible
        ? 'Cette table utilise la version $protocolVersion de Poker Local'
              '${peerVersion == null ? '' : ', votre téléphone la version $peerVersion'}. '
              "Mettez à jour l'application sur tous les téléphones."
        : null;
    final error = ErrorPayload(
      code: code,
      message: message,
      fatal: true,
      details: detail,
    );
    final channel = _channel;
    if (_state == _State.open && channel != null) {
      send(MessageType.error, jsonEncode(error.toJson()));
    } else {
      _socket.add(
        ClearFrame(
          version: protocolVersion,
          tableId: _host.tableId,
          seq: 0,
          type: MessageType.error,
          payload: error.toJson(),
        ).encode(),
      );
    }
    close(
      code == ErrorCode.versionIncompatible
          ? CloseCodes.versionIncompatible
          : CloseCodes.protocolError,
      code.wire,
    );
  }
}
