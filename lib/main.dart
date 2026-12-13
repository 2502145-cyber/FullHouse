import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';

void main() => runApp(const FullHouseApp());

class FullHouseApp extends StatelessWidget {
  const FullHouseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Full House',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.green,
        useMaterial3: true,
        // Dark "felt" green behind everything.
        scaffoldBackgroundColor: const Color(0xFF0F3B2E),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}