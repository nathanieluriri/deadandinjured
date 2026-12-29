import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// Shorebird patches. In a build that Shorebird did not make, every call does nothing.
class Updater extends ChangeNotifier {
  final _shorebird = ShorebirdUpdater();
  bool ready = false;
  int? patch;
  String version = '';

  bool get available => !kIsWeb && _shorebird.isAvailable;

  /// Fetches a waiting patch in the background. It starts with the next launch, never during a match.
  Future<void> check() async {
    try {
      version = (await PackageInfo.fromPlatform()).version;
      notifyListeners();
    } catch (_) {}
    if (!available) return;
    try {
      patch = (await _shorebird.readCurrentPatch())?.number;
      final status = await _shorebird.checkForUpdate();
      if (status == UpdateStatus.outdated) await _shorebird.update();
      ready = status == UpdateStatus.outdated || status == UpdateStatus.restartRequired;
      notifyListeners();
    } catch (e) {
      debugPrint('Update check: $e');
    }
  }
}
