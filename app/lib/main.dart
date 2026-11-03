import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/home_screen.dart';

void main() => runApp(const ProviderScope(child: HomeDeviceManagerApp()));

class HomeDeviceManagerApp extends StatelessWidget {
  const HomeDeviceManagerApp({super.key});

  static const _seed = Color(0xFFFF8A3D);

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ma maison',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: _seed,
      useMaterial3: true,
      fontFamily: 'Roboto',
    ),
    darkTheme: ThemeData(
      colorSchemeSeed: _seed,
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: 'Roboto',
    ),
    home: const HomeScreen(),
  );
}
