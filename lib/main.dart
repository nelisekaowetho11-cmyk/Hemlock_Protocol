
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/activity_screen.dart';
import 'screens/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PrimeNetApp());
}

const Color primeBlue = Color(0xFF168CFF);
const Color primeCyan = Color(0xFF00C8FF);
const Color primeNavy = Color(0xFF071224);

class PrimeNetApp extends StatefulWidget {
  const PrimeNetApp({super.key});

  @override
  State<PrimeNetApp> createState() => _PrimeNetAppState();
}

class _PrimeNetAppState extends State<PrimeNetApp> {
  bool darkMode = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PrimeNet VPN',
      debugShowCheckedModeBanner: false,
      themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: primeNavy,
        colorScheme: const ColorScheme.dark(
          primary: primeBlue,
          secondary: primeCyan,
          surface: Color(0xFF101F36),
        ),
        useMaterial3: true,
      ),
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primeBlue,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: PrimeNetShell(
        darkMode: darkMode,
        onThemeChanged: (value) {
          setState(() => darkMode = value);
        },
      ),
    );
  }
}

class PrimeNetShell extends StatefulWidget {
  const PrimeNetShell({
    super.key,
    required this.darkMode,
    required this.onThemeChanged,
  });

  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;

  @override
  State<PrimeNetShell> createState() => _PrimeNetShellState();
}

class _PrimeNetShellState extends State<PrimeNetShell> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = const [
      HomeScreen(),
      AccountsScreen(),
      ActivityScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: [
          ...pages,
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Connect',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Accounts',
          ),
          NavigationDestination(
            icon: Icon(Icons.query_stats_outlined),
            selectedIcon: Icon(Icons.query_stats),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
