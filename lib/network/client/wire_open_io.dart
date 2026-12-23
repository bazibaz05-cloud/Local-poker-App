import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Ouvre un WebSocket vers [uri] avec `dart:io`.
WebSocketChannel openWebSocketChannel(Uri uri, Duration timeout) =>
    IOWebSocketChannel.connect(uri, connectTimeout: timeout);
