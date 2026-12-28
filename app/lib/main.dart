import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'speed_test.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Dead & Injured',
    color: const Color(0xFF17171B),
    debugShowCheckedModeBanner: false,
    textStyle: const TextStyle(color: Color(0xFFF4EFE6), fontSize: 16, height: 1.4),
    builder: (context, _) => const SpeedTest(),
  );
}
