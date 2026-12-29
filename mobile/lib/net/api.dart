import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'key_store.dart';

class ApiError implements Exception {
  const ApiError(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

class Player {
  Player(Map j)
    : name = j['name'] as String,
      secured = j['secured'] == true,
      google = j['google'] == true,
      apple = j['apple'] == true,
      wins = j['wins'] as int? ?? 0,
      losses = j['losses'] as int? ?? 0,
      draws = j['draws'] as int? ?? 0,
      kills = j['kills'] as int? ?? 0,
      best = j['best'] as int?;
  final String name;
  final bool secured, google, apple;
  final int wins, losses, draws, kills;
  final int? best;
}

const server = String.fromEnvironment(
  'SERVER',
  defaultValue: 'https://dead-and-injured.uririnathaniel.workers.dev',
);

class Api extends ChangeNotifier {
  Api({String? base, http.Client? client})
    : base = Uri.parse(base ?? (kIsWeb && !const bool.hasEnvironment('SERVER') ? Uri.base.origin : server)),
      _http = client ?? http.Client();
  final Uri base;
  final http.Client _http;
  static const _keys = KeyStore();
  String? _token;
  Player? player;

  /// A word from the owner, or a request to update.
  String notice = '';

  Map<String, String> get headers => {
    'X-Client': 'app',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };
  Uri socket(String path) => base.resolve(path).replace(scheme: base.scheme == 'http' ? 'ws' : 'wss');
  String invite(String code) => base.resolve('/r/$code').toString();

  Future<Map<String, Object?>> call(String path, [Map<String, Object?>? body]) async {
    final url = base.resolve(path);
    final http.Response r;
    try {
      r =
          await (body == null
                  ? _http.get(url, headers: headers)
                  : _http.post(
                      url,
                      headers: {...headers, 'Content-Type': 'application/json'},
                      body: jsonEncode(body),
                    ))
              .timeout(const Duration(seconds: 12));
    } catch (_) {
      throw const ApiError('No line to headquarters. Check your connection.');
    }
    Map<String, Object?> j;
    try {
      j = (jsonDecode(r.body) as Map).cast();
    } catch (_) {
      throw ApiError('Headquarters sent something unreadable (${r.statusCode}).', r.statusCode);
    }
    if (r.statusCode >= 400) throw ApiError(j['error'] as String? ?? 'That did not work', r.statusCode);
    return j;
  }

  Future<void> _news() async {
    try {
      final j = await call('/api/app');
      final build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 1;
      notice = (j['oldest'] as num) > build
          ? 'This version is too old to play online. Update the game.'
          : j['notice'] as String? ?? '';
      if (notice.isNotEmpty) notifyListeners();
    } catch (_) {}
  }

  Future<void> restore() async {
    unawaited(_news());
    _token = await _keys.read();
    if (_token == null && !kIsWeb) return;
    try {
      _take(await call('/api/me'));
    } on ApiError {
      return;
    }
  }

  void _take(Map<String, Object?> j) {
    player = j['player'] == null ? null : Player(j['player'] as Map);
    if (j['token'] case final String t) {
      _token = t;
      _keys.write(t);
    }
    notifyListeners();
  }

  Future<void> refresh() async => _take(await call('/api/me'));
  Future<void> enlist(String name) async => _take(await call('/api/enlist', {'name': name}));
  Future<void> login(String name, String password) async =>
      _take(await call('/api/login', {'name': name, 'password': password}));
  Future<void> setPassword(String password) async =>
      _take(await call('/api/password', {'password': password}));

  /// Signs in or links with a Google or Apple token. False when the account is new and needs a callsign.
  Future<bool> provider(String which, String token, {String? name}) async {
    final j = await call('/api/auth/$which/token', {'token': token, 'name': ?name});
    if (j['fresh'] == true) return false;
    _take(j);
    return true;
  }

  Future<void> logout() async {
    await call('/api/logout', {}).catchError((_) => <String, Object?>{});
    await _forget();
  }

  Future<void> delete(String name) async {
    await call('/api/account/delete', {'name': name});
    await _forget();
  }

  Future<void> _forget() async {
    _token = null;
    player = null;
    await _keys.write(null);
    notifyListeners();
  }
}
