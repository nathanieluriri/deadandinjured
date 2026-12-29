import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../match/source.dart';
import 'api.dart';
import 'socket_io.dart' if (dart.library.js_interop) 'socket_web.dart';

/// A match in a server room. Comes back by itself when the line drops: the server's state is the truth.
class RemoteMatch extends MatchSource {
  RemoteMatch(this.api, this.code);
  final Api api;
  final String code;
  WebSocketChannel? _ws;
  Timer? _ping, _retry;
  int _tries = 0;
  bool _closed = false, _opened = false, _everOpened = false;

  @override
  bool get local => false;

  @override
  void start() => _connect();

  void _connect() {
    _retry?.cancel();
    if (_closed) return;
    _opened = false;
    final ws = _ws = openSocket(api.socket('/ws/room/$code'), api.headers);
    ws.stream.listen(
      (data) {
        if (ws != _ws) return;
        if (!_opened) {
          _opened = _everOpened = true;
          _tries = 0;
          _status('', false);
        }
        final m = (jsonDecode(data as String) as Map).cast<String, Object?>();
        if (m['t'] != 'pong') onMessage?.call(m);
      },
      onError: (_) {},
      onDone: () {
        if (ws == _ws) _dropped(ws.closeCode);
      },
      cancelOnError: false,
    );
    ws.ready.catchError((_) {});
    _ping?.cancel();
    _ping = Timer.periodic(const Duration(seconds: 20), (_) => _put({'t': 'ping'}));
  }

  void _status(String text, bool cut) => onMessage?.call({'t': 'status', 'text': text, 'cut': cut});

  void _dropped(int? why) {
    _ping?.cancel();
    if (_closed) return;
    if (why == 4001) return _status('This match is open on another device.', true);
    if (why == 4004) return _status('The room has closed.', true);
    _tries++;
    if (!_everOpened && _tries >= 3) return _status('refused', true);
    _status('The line is down. Reconnecting.', true);
    _retry = Timer(Duration(milliseconds: math.min(8000, 600 * math.pow(2, _tries - 1).toInt())), _connect);
  }

  void _put(Json m) {
    try {
      _ws?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  @override
  void send(Json message) => _put(message);

  /// Back from the background: a socket may look alive long after the phone has lost it.
  @override
  void resume() {
    if (_closed) return;
    _ws?.sink.close();
    _tries = 0;
    _connect();
  }

  @override
  void close() {
    _closed = true;
    _ping?.cancel();
    _retry?.cancel();
    _ws?.sink.close(1000);
  }
}

/// The quick match queue.
class Search {
  Search(this.api, Orders orders, {required this.onQueue, required this.onMatched, required this.onFail}) {
    final ws = _ws = openSocket(api.socket('/ws/lobby?o=${orders.pack()}'), api.headers);
    _ping = Timer.periodic(const Duration(seconds: 20), (_) => _ws.sink.add('{"t":"ping"}'));
    ws.ready.catchError((_) {});
    ws.stream.listen(
      (data) {
        final m = jsonDecode(data as String) as Map;
        if (m['t'] == 'queue') onQueue(m['n'] as int);
        if (m['t'] == 'matched') {
          _done = true;
          onMatched(m['code'] as String);
        }
      },
      onError: (_) {},
      onDone: () {
        _ping.cancel();
        if (!_done) onFail();
      },
    );
  }
  final Api api;
  final void Function(int n) onQueue;
  final void Function(String code) onMatched;
  final void Function() onFail;
  late final WebSocketChannel _ws;
  bool _done = false;
  late final Timer _ping;

  void cancel() {
    _done = true;
    _ping.cancel();
    _ws.sink.close(1000);
  }
}
