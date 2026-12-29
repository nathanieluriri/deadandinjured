import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Google and Apple sign-in. Each stays hidden until a build turns it on with its `--dart-define`, because a button
/// without the owner's accounts behind it can only fail.
abstract final class SignIn {
  static const _googleServer = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const _googleIos = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
  static const _apple = bool.fromEnvironment('APPLE_SIGN_IN');

  static bool get _appleDevice =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);
  static bool get google =>
      _googleServer != '' &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || _appleDevice && _googleIos != '');
  static bool get apple => _apple && _appleDevice;

  static bool _started = false;

  /// The ID token, or null when the player changed their mind.
  static Future<String?> token(String which) async {
    if (which == 'apple') {
      try {
        return (await SignInWithApple.getAppleIDCredential(scopes: const [])).identityToken;
      } on SignInWithAppleAuthorizationException catch (e) {
        if (e.code == AuthorizationErrorCode.canceled) return null;
        rethrow;
      }
    }
    final g = GoogleSignIn.instance;
    if (!_started) {
      await g.initialize(clientId: _appleDevice ? _googleIos : null, serverClientId: _googleServer);
      _started = true;
    }
    try {
      return (await g.authenticate()).authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}
