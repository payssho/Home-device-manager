import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/home_screen.dart';
import 'ui/theme.dart';

void main() => runApp(const ProviderScope(child: HomeDeviceManagerApp()));

class HomeDeviceManagerApp extends StatelessWidget {
  const HomeDeviceManagerApp({super.key, this.themeMode = ThemeMode.system});

  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ma maison',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    themeMode: themeMode,
    home: const HomeScreen(),
  );
}
