
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

const Map<String, Map<String, String>> primeNetNavigationTranslations = {
  'English': {
    'home': 'Home',
    'usage': 'Usage',
    'settings': 'Settings',
    'guide': 'Guide',
  },
  'English (UK)': {
    'home': 'Home',
    'usage': 'Usage',
    'settings': 'Settings',
    'guide': 'Guide',
  },
  'isiZulu': {
    'home': 'Ikhaya',
    'usage': 'Ukusetshenziswa',
    'settings': 'Izilungiselelo',
    'guide': 'Umhlahlandlela',
  },
  'isiXhosa': {
    'home': 'Ekhaya',
    'usage': 'Ukusetyenziswa',
    'settings': 'Iisetingi',
    'guide': 'Isikhokelo',
  },
  'Afrikaans': {
    'home': 'Tuis',
    'usage': 'Gebruik',
    'settings': 'Instellings',
    'guide': 'Gids',
  },
  'Sepedi': {
    'home': 'Gae',
    'usage': 'Tšhomišo',
    'settings': 'Dipeakanyo',
    'guide': 'Tlhahlo',
  },
  'Setswana': {
    'home': 'Gae',
    'usage': 'Tiriso',
    'settings': 'Dithulaganyo',
    'guide': 'Kaelo',
  },
  'Sesotho': {
    'home': 'Lapeng',
    'usage': 'Tshebediso',
    'settings': 'Di-setting',
    'guide': 'Tataiso',
  },
  'itsonga': {
    'home': 'Kaya',
    'usage': 'Matirhiselo',
    'settings': 'Switirhisiwa',
    'guide': 'Xiletelo',
  },
  'siSwati': {
    'home': 'Ekhaya',
    'usage': 'Kusetjentiswa',
    'settings': 'Tisethingi',
    'guide': 'Umhlahlandlela',
  },
  'Tshivenda': {
    'home': 'Hayani',
    'usage': 'Matshumisele',
    'settings': 'Nzudzanyo',
    'guide': 'Tsivhudzo',
  },
  'isiNdebele': {
    'home': 'Ekhaya',
    'usage': 'Ukusetjenziswa',
    'settings': 'Amalungiselelo',
    'guide': 'Umhlahlandlela',
  },
};

class PrimeNetApp extends StatefulWidget {
  const PrimeNetApp({super.key});

  @override
  State<PrimeNetApp> createState() => _PrimeNetAppState();
}

class _PrimeNetAppState extends State<PrimeNetApp> {
  bool darkMode = true;
  String language = 'English';
  bool _preferencesLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (!mounted) return;

      setState(() {
        darkMode = (prefs.getString('primenet_theme') ?? 'Dark') !=
            'Light';
        language = prefs.getString('primenet_language') ?? 'English';

        if (!primeNetNavigationTranslations.containsKey(language)) {
          language = 'English';
        }

        _preferencesLoaded = true;
      });
    } catch (error) {
      debugPrint('PrimeNet preferences could not be loaded: $error');

      if (mounted) {
        setState(() => _preferencesLoaded = true);
      }
    }
  }

  void changeTheme(bool value) {
    setState(() => darkMode = value);
    _saveTheme(value);
  }

  Future<void> _saveTheme(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'primenet_theme',
        value ? 'Dark' : 'Light',
      );
    } catch (error) {
      debugPrint('PrimeNet theme could not be saved: $error');
    }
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
      child: PrimeNetLanguageScope(
        language: language,
        translations: primeNetNavigationTranslations[language]!,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'PrimeNet VPN',
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
          home: const PrimeNetShell(),
        ),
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

class PrimeNetLanguageScope extends InheritedWidget {
  final String language;
  final Map<String, String> translations;

  const PrimeNetLanguageScope({
    super.key,
    required this.language,
    required this.translations,
    required super.child,
  });

  static PrimeNetLanguageScope of(BuildContext context) {
    final result = context
        .dependOnInheritedWidgetOfExactType<PrimeNetLanguageScope>();

    assert(result != null, 'PrimeNetLanguageScope not found in widget tree.');
    return result!;
  }

  String text(String key) => translations[key] ?? key;

  @override
  bool updateShouldNotify(PrimeNetLanguageScope oldWidget) {
    return language != oldWidget.language;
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
    final language = PrimeNetLanguageScope.of(context);

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: language.text('home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.data_usage_outlined),
            selectedIcon: const Icon(Icons.data_usage),
            label: language.text('usage'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: language.text('settings'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.menu_book_outlined),
            selectedIcon: const Icon(Icons.menu_book),
            label: language.text('guide'),
          ),
        ],
      ),
    );
  }
}
