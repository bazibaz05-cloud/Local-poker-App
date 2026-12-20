import 'dart:async';

import 'package:web_socket_channel/io.dart';

/// Socket texte utilisé par le client (abstrait pour les tests).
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

/// Connecteur par défaut : `web_socket_channel` sur `dart:io`.
Future<WireSocket> connectWebSocket(Uri uri, Duration timeout) async {
  final channel = IOWebSocketChannel.connect(uri, connectTimeout: timeout);
  await channel.ready.timeout(timeout);
  return _ChannelSocket(channel);
}

final class _ChannelSocket implements WireSocket {
  _ChannelSocket(this._channel);

  final IOWebSocketChannel _channel;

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
