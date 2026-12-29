import 'package:web_socket_channel/web_socket_channel.dart';

/// Browsers cannot set headers on a socket. There the game is served from the server's own address and the session
/// is its cookie.
WebSocketChannel openSocket(Uri url, Map<String, String> headers) => WebSocketChannel.connect(url);
