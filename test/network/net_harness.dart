import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

/// Attend que [condition] soit vraie (sondage toutes les 5 ms).
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  String reason = 'condition',
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) fail('Délai dépassé : $reason');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Table réelle (hôte + serveur WebSocket) sur la boucle locale.
final class LiveTable {
  LiveTable._(this.clock, this.host, this.server, this.identity, this.port);

  /// Démarre une table sur un port libre.
  static Future<LiveTable> start({
    TableConfig? config,
    HostTimings timings = const HostTimings(
      gameStartDelay: Duration(milliseconds: 50),
    ),
  }) async {
    final clock = SystemClock();
    final host = TableHost(
      tableId: 'K7Q2MX',
      config: config ?? TableConfig(),
      clock: clock,
      timings: timings,
    );
    final identity = await X25519KeyPair.generate();
    final server = PokerServer(host: host, identity: identity, clock: clock);
    final port = await server.start(
      address: InternetAddress.loopbackIPv4,
      port: 0,
      fallback: const [],
    );
    return LiveTable._(clock, host, server, identity, port);
  }

  /// Horloge de l'hôte.
  final SystemClock clock;

  /// Table.
  final TableHost host;

  /// Serveur.
  final PokerServer server;

  /// Identité de l'hôte.
  final X25519KeyPair identity;

  /// Port d'écoute.
  final int port;

  /// Contenu du QR code.
  JoinInfo get joinInfo => JoinInfo(
    ip: '127.0.0.1',
    port: port,
    tableId: host.tableId,
    hostPublicKey: identity.publicKey,
  );

  /// Cible pour un client.
  HostTarget get target => HostTarget.fromJoinInfo(joinInfo);

  /// Arrête le serveur et la table.
  Future<void> stop() async {
    await server.stop();
    host.close();
  }
}

/// WebSocket brut, pour parler au serveur sans le client.
final class RawPeer {
  RawPeer._(this.socket) {
    socket.listen(
      (data) {
        _frames.add(data);
        _wake();
      },
      onDone: () {
        _closed = true;
        _wake();
      },
    );
  }

  /// Ouvre une connexion vers [port].
  static Future<RawPeer> connect(int port) async =>
      RawPeer._(await WebSocket.connect('ws://127.0.0.1:$port$webSocketPath'));

  /// Socket.
  final WebSocket socket;

  final List<Object?> _frames = [];
  final List<Completer<void>> _waiters = [];
  int _read = 0;
  bool _closed = false;

  void _wake() {
    for (final w in _waiters) {
      if (!w.isCompleted) w.complete();
    }
    _waiters.clear();
  }

  /// Tout ce qui a été reçu (texte brut).
  List<Object?> get received => List.unmodifiable(_frames);

  /// Prochaine trame reçue.
  Future<Object?> next({Duration timeout = const Duration(seconds: 3)}) async {
    while (_read >= _frames.length) {
      if (_closed) throw StateError('Connexion fermée');
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future.timeout(timeout);
    }
    return _frames[_read++];
  }

  /// Prochaine trame, décodée.
  Future<Frame> nextFrame() async => decodeFrame(await next());

  /// Attend la fermeture et renvoie son code.
  Future<int?> closed({Duration timeout = const Duration(seconds: 3)}) async {
    while (!_closed) {
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future.timeout(timeout);
    }
    return socket.closeCode;
  }

  /// Envoie un texte.
  void send(String text) => socket.add(text);

  /// Ferme la connexion.
  Future<void> close() => socket.close();
}

/// Client brut ayant terminé la poignée de main.
final class RawSession {
  RawSession._(this.peer, this.channel, this.firstFrame, this.ack);

  /// Se connecte, vérifie le `HELLO`, envoie `JOIN` et attend `JOIN_ACK`.
  static Future<RawSession> join(int port, String pseudo) async {
    final peer = await RawPeer.connect(port);
    final hello = await peer.nextFrame() as ClearFrame;
    final payload = HelloPayload.fromJson(hello.payload);
    final handshake = await ClientHandshake.start(
      hostPublicKey: payload.hostPublicKey,
      tableId: payload.tableId,
    );
    final first = handshake.channel
        .seal(
          MessageType.join,
          jsonEncode(JoinPayload(pseudo: pseudo).toJson()),
          clientPublicKey: handshake.clientPublicKey,
        )
        .encode();
    peer.send(first);
    final ack = handshake.channel.open(await peer.nextFrame() as SealedFrame);
    return RawSession._(peer, handshake.channel, first, ack);
  }

  /// Connexion.
  final RawPeer peer;

  /// Canal chiffré.
  final SecureChannel channel;

  /// Première trame envoyée (pour les tests de rejeu).
  final String firstFrame;

  /// Réponse de l'hôte.
  final ProtocolMessage ack;

  /// Message suivant, déchiffré.
  Future<ProtocolMessage> nextMessage() async =>
      channel.open(await peer.nextFrame() as SealedFrame);

  /// Message suivant de type [type] (les autres sont ignorés).
  Future<ProtocolMessage> nextOf(MessageType type) async {
    while (true) {
      final message = await nextMessage();
      if (message.type == type) return message;
    }
  }

  /// Chiffre un message sans l'envoyer.
  String seal(MessageType type, JsonMap payload) =>
      channel.seal(type, jsonEncode(payload)).encode();
}
