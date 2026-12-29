import 'dart:io';

import 'package:deadandinjured/platform/updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app knows its own version', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+$appBuild\n'));
  });
}
