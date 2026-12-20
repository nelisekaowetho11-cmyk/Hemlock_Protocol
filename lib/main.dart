
import 'package:flutter/material.dart';
import 'package:sing_box/sing_box.dart';

import 'screens/home_screen.dart';
import 'screens/usage_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/guide_screen.dart';

bool primeNetVpnEngineReady = false;
String? primeNetVpnEngineError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await SingBox.instance.initialize(
      const SingBoxOptions(
        android: SingBoxAndroidOptions(
          notificationTitle: 'PrimeNet VPN',
          stopActionTitle: 'Disconnect',
        ),
      ),
    );

    primeNetVpnEngineReady = true;
  } catch (error) {
    primeNetVpnEngineError = error.toString();
    debugPrint('PrimeNet VPN engine initialization failed: $error');
  }

  runApp(const PrimeNetApp());
}

const Color primeBlue = Color(0xFF168CFF);
const Color primeCyan = Color(0xFF00C8FF);
const Color primeNavy = Color(0xFF071224);
const Color primePanel = Color(0xFF101F36);
const Color primeGold = Color(0xFFD3AB4B);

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
    final darkTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: primeNavy,
      colorScheme: const ColorScheme.dark(
        primary: primeBlue,
        secondary: primeCyan,
        surface: primePanel,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: primeNavy,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      cardColor: primePanel,
    );

    final lightTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primeBlue,
        brightness: Brightness.light,
      ),
    );

    return PrimeNetThemeScope(
      darkMode: darkMode,
      onThemeChanged: changeTheme,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'PrimeNet VPN',
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
        home: const PrimeNetShell(),
      ),
    );
  }
}

class PrimeNetThemeScope extends InheritedWidget {
  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;

  const PrimeNetThemeScope({
    super.key,
    required this.darkMode,
    required this.onThemeChanged,
    required super.child,
  });

  static PrimeNetThemeScope of(BuildContext context) {
    final result =
        context.dependOnInheritedWidgetOfExactType<PrimeNetThemeScope>();

    assert(result != null, 'PrimeNetThemeScope not found in widget tree.');
    return result!;
  }

  @override
  bool updateShouldNotify(PrimeNetThemeScope oldWidget) {
    return darkMode != oldWidget.darkMode ||
        onThemeChanged != oldWidget.onThemeChanged;
  }
}

class PrimeNetShell extends StatefulWidget {
  const PrimeNetShell({super.key});

  @override
  State<PrimeNetShell> createState() => _PrimeNetShellState();
}

class _PrimeNetShellState extends State<PrimeNetShell> {
  int selectedIndex = 0;

  static const List<Widget> pages = [
    HomeScreen(),
    UsageScreen(),
    SettingsScreen(),
    GuideScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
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
