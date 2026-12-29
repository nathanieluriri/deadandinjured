import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

import 'audio/sound.dart';
import 'bench/field_test_screen.dart';
import 'career/store.dart';
import 'menu/hq.dart';
import 'net/api.dart';
import 'platform/updater.dart';
import 'shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  if (view.physicalSize.shortestSide / view.devicePixelRatio < 600) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['fonts'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final hq = Hq(store: await Store.load(), sound: Sound(), api: Api(), updater: Updater());
  runApp(DeadAndInjured(hq, three: !const bool.fromEnvironment('FLAT')));
}

class DeadAndInjured extends StatelessWidget {
  const DeadAndInjured(this.hq, {super.key, this.three = true});
  final Hq hq;
  final bool three;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Dead & Injured',
    color: Tone.ember,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(settings, builder) =>
        PageRouteBuilder<T>(settings: settings, pageBuilder: (c, _, _) => builder(c)),
    builder: (context, child) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: DefaultTextStyle(style: Type.small, child: child!),
    ),
    home: const bool.fromEnvironment('FIELD_TEST')
        ? const MaterialApp(home: FieldTestScreen())
        : Shell(hq, three: three),
  );
}
