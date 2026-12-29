import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the session. Linux gets a file only its user can read: the plugin there ends the whole program when no
/// keyring service is running.
class KeyStore {
  const KeyStore();
  static const _name = 'session';
  static const _safe = FlutterSecureStorage(
    // The older macOS key store needs no paid signing entitlement.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  File? get _file {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) return null;
    final env = Platform.environment;
    final data = env['XDG_DATA_HOME'] ?? '${env['HOME']}/.local/share';
    return File('$data/com.uririnathaniel.deadandinjured/$_name');
  }

  Future<String?> read() async {
    try {
      final f = _file;
      if (f == null) return kIsWeb ? null : await _safe.read(key: _name);
      return f.existsSync() ? f.readAsStringSync() : null;
    } catch (e) {
      debugPrint('Key store: $e');
      return null;
    }
  }

  Future<void> write(String? token) async {
    try {
      final f = _file;
      if (f == null) {
        if (kIsWeb) return;
        await (token == null ? _safe.delete(key: _name) : _safe.write(key: _name, value: token));
      } else if (token == null) {
        if (f.existsSync()) f.deleteSync();
      } else {
        f.createSync(recursive: true);
        await Process.run('chmod', ['600', f.path]);
        f.writeAsStringSync(token);
      }
    } catch (e) {
      debugPrint('Key store: $e');
    }
  }
}
