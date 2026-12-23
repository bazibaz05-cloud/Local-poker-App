import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'wire_open_io.dart' if (dart.library.js_interop) 'wire_open_web.dart';

/// Socket texte entre un client et l'hôte (abstrait pour les tests et la
/// partie de démonstration).
abstract interface class WireSocket {
  /// Trames reçues.
  Stream<Object?> get frames;

  /// Envoie une trame texte.
  void send(String text);

  /// Ferme le socket.
  Future<void> close([int? code, String? reason]);

  /// Code de fermeture reçu, une fois le socket fermé.
  int? get closeCode;
}

/// Ouvre un socket vers [uri] en au plus [timeout].
typedef WireConnector = Future<WireSocket> Function(Uri uri, Duration timeout);

/// Connecteur par défaut : `web_socket_channel`, sur `dart:io` ou sur le
/// WebSocket du navigateur.
Future<WireSocket> connectWebSocket(Uri uri, Duration timeout) async {
  final channel = openWebSocketChannel(uri, timeout);
  try {
    await channel.ready.timeout(timeout);
  } on TimeoutException {
    // Le navigateur n'a pas de délai d'ouverture : on abandonne nous-mêmes.
    unawaited(channel.sink.close().catchError((Object _) {}));
    rethrow;
  }
  return _ChannelSocket(channel);
}

final class _ChannelSocket implements WireSocket {
  _ChannelSocket(this._channel);

  final WebSocketChannel _channel;

  @override
  Stream<Object?> get frames => _channel.stream;

  @override
  void send(String text) => _channel.sink.add(text);

  @override
  Future<void> close([int? code, String? reason]) async {
    await _channel.sink.close(code, reason);
  }

  @override
  int? get closeCode => _channel.closeCode;
}

/// Deux sockets reliés en mémoire, sans réseau : ce que l'un envoie, l'autre
/// le reçoit.
(WireSocket, WireSocket) wireSocketPair() {
  final a = _MemorySocket();
  final b = _MemorySocket();
  a._peer = b;
  b._peer = a;
  return (a, b);
}

final class _MemorySocket implements WireSocket {
  // Fermé par close(), de ce côté ou de l'autre.
  // ignore: close_sinks
  final StreamController<Object?> _incoming = StreamController<Object?>();
  late final _MemorySocket _peer;
  int? _closeCode;

  @override
  Stream<Object?> get frames => _incoming.stream;

  @override
  void send(String text) {
    if (!_peer._incoming.isClosed) _peer._incoming.add(text);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    for (final side in [this, _peer]) {
      if (side._incoming.isClosed) continue;
      side._closeCode = code;
      unawaited(side._incoming.close());
    }
  }

  @override
  int? get closeCode => _closeCode;
}
