import 'package:web_socket_channel/web_socket_channel.dart';

/// Ouvre un WebSocket vers [uri] avec celui du navigateur ([timeout] est
/// appliqué par l'appelant).
WebSocketChannel openWebSocketChannel(Uri uri, Duration timeout) =>
    WebSocketChannel.connect(uri);
