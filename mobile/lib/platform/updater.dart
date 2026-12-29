import 'package:flutter/foundation.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// Kept equal to pubspec.yaml by a test.
const appVersion = '1.0.0', appBuild = 1;

/// Shorebird patches. In a build that Shorebird did not make, every call does nothing.
class Updater extends ChangeNotifier {
  final _shorebird = ShorebirdUpdater();
  bool ready = false;
  int? patch;

  bool get available => !kIsWeb && _shorebird.isAvailable;

  /// Fetches a waiting patch in the background. It starts with the next launch, never during a match.
  Future<void> check() async {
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
