import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/usage_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/guide_screen.dart';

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

  void changeTheme(bool value) {
    setState(() {
      darkMode = value;
    });
  }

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

      home: PrimeNetThemeScope(
        darkMode: darkMode,
        onThemeChanged: changeTheme,
        child: const PrimeNetShell(),
      ),
    );
  }
}

class PrimeNetThemeScope extends InheritedWidget {
  const PrimeNetThemeScope({
    super.key,
    required this.darkMode,
    required this.onThemeChanged,
    required super.child,
  });

  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;

  static PrimeNetThemeScope of(BuildContext context) {
    final result = context.dependOnInheritedWidgetOfExactType<
        PrimeNetThemeScope>();

    assert(result != null, 'PrimeNetThemeScope not found');
    return result!;
  }

  @override
  bool updateShouldNotify(PrimeNetThemeScope oldWidget) {
    return darkMode != oldWidget.darkMode;
  }
}

class PrimeNetShell extends StatefulWidget {
  const PrimeNetShell({super.key});

  @override
  State<PrimeNetShell> createState() => _PrimeNetShellState();
}

class _PrimeNetShellState extends State<PrimeNetShell> {
  int selectedIndex = 0;

  final List<Widget> screens = [
    const HomeScreen(),
    const UsageScreen(),
    const SettingsScreen(),
    const GuideScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: screens,
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.data_usage_outlined),
            selectedIcon: Icon(Icons.data_usage),
            label: 'Usage',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Guide',
          ),
        ],
      ),
    );
  }
}
