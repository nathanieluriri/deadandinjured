import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'bench/field_test_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const DeadAndInjured());
}

class DeadAndInjured extends StatelessWidget {
  const DeadAndInjured({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Dead & Injured',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffe07a48), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xff17171b),
    ),
    home: const FieldTestScreen(),
  );
}
