import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../client/wire_socket.dart';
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
import 'web_page.dart';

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
  ///
  /// [webPage] : fichiers de la version navigateur, servis en HTTP sur le même
  /// port. Sans eux, toute requête ordinaire reçoit 404.
  PokerServer({
    required this.host,
    required this.identity,
    this.webPage,
    Clock? clock,
  }) : _clock = clock ?? SystemClock();

  /// Table servie.
  final TableHost host;

  /// Paire de clés X25519 de la table (sa clé publique est dans le QR).
  final X25519KeyPair identity;

  /// Version navigateur de l'appli, si ce serveur la propose.
  final WebPageLoader? webPage;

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

  /// Connecte un client de cette appli sans passer par le réseau (partie de
  /// démonstration, seule possibilité dans un navigateur).
  Future<WireSocket> connectInMemory(Uri uri, Duration timeout) async {
    final (client, server) = wireSocketPair();
    _connections.add(_ServerConnection(this, server));
    return client;
  }

  /// « gzip;q=0 » est un refus.
  static bool _acceptsGzip(List<String>? accepted) => (accepted ?? const [])
      .expand((value) => value.toLowerCase().split(','))
      .map(HeaderValue.parse)
      .any(
        (coding) =>
            coding.value == 'gzip' &&
            (double.tryParse(coding.parameters['q'] ?? '1') ?? 0) > 0,
      );

  Future<void> _sendPage(HttpRequest request) async {
    final response = request.response;
    try {
      final segments = request.uri.pathSegments.where((s) => s.isNotEmpty);
      final path = segments.isEmpty ? webPageIndex : segments.join('/');
      final readable = request.method == 'GET' || request.method == 'HEAD';
      // Un segment décodé peut contenir « / » : pas de remontée de dossier.
      final safe = !path.contains('..') && !path.contains(r'\');
      final file = readable && safe ? await webPage?.call(path) : null;
      if (file == null) {
        response
          ..statusCode = HttpStatus.notFound
          ..write('Poker Local');
      } else {
        response.headers
          ..set(HttpHeaders.contentTypeHeader, webContentType(path))
          // Une autre table, d'une autre version, peut avoir la même adresse.
          ..set(HttpHeaders.cacheControlHeader, 'no-cache')
          ..set(HttpHeaders.varyHeader, HttpHeaders.acceptEncodingHeader);
        // Tous les navigateurs acceptent gzip ; sinon, on décompresse.
        final accepted = request.headers[HttpHeaders.acceptEncodingHeader];
        final asGzip = file.gzipped && _acceptsGzip(accepted);
        if (asGzip) {
          response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
        }
        final bytes = file.gzipped && !asGzip
            ? gzip.decode(file.bytes)
            : file.bytes;
        response.contentLength = bytes.length;
        if (request.method == 'GET') response.add(bytes);
      }
      await response.close();
    } on Object {
      // Page fermée pendant l'envoi, ou chemin illisible : le navigateur
      // redemandera.
      await response.close().catchError((Object _) {});
    }
  }

  Future<void> _onRequest(HttpRequest request) async {
    if (request.uri.path != webSocketPath ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      return _sendPage(request);
    }
    try {
      // Le socket est fermé par la connexion elle-même (close / _onDone).
      _connections.add(
        _ServerConnection(
          this,
          _IoSocket(
            await WebSocketTransformer.upgrade(
              request,
              compression: CompressionOptions.compressionOff,
            ),
          ),
        ),
      );
    } on WebSocketException {
      return;
    }
  }
}

final class _IoSocket implements WireSocket {
  _IoSocket(this._socket);

  final WebSocket _socket;

  @override
  Stream<Object?> get frames => _socket;

  @override
  void send(String text) => _socket.add(text);

  @override
  Future<void> close([int? code, String? reason]) =>
      _socket.close(code, reason);

  @override
  int? get closeCode => _socket.closeCode;
}

enum _State { handshaking, open, closed }

/// Une connexion WebSocket côté hôte.
final class _ServerConnection implements HostLink {
  _ServerConnection(this._server, this._socket) {
    _subscription = _socket.frames.listen(
      _onData,
      onDone: _onDone,
      onError: (Object _) => _onDone(),
      cancelOnError: true,
    );
    final hello = HelloPayload(
      tableId: _host.tableId,
      hostPublicKey: _server.identity.publicKey,
    );
    _socket.send(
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
  final WireSocket _socket;
  late final StreamSubscription<dynamic> _subscription;
  late final ScheduledTask _handshakeTimer;
  _State _state = _State.handshaking;
  SecureChannel? _channel;

  TableHost get _host => _server.host;

  @override
  void send(MessageType type, String payloadJson) {
    final channel = _channel;
    if (_state != _State.open || channel == null) return;
    _socket.send(channel.seal(type, payloadJson).encode());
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
      _socket.send(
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
