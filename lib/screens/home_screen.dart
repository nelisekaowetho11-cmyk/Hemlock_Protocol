
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color background = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color cyan = Color(0xFF00C8FF);
  static const Color gold = Color(0xFFD3AB4B);
  static const Color muted = Color(0xFF8FA5C2);

  Future<void> _contactOwner() async {
    final uri = Uri.parse('https://wa.me/27728582891');

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        _message('Could not open WhatsApp.');
      }
    } catch (_) {
      if (mounted) _message('Could not open WhatsApp.');
    }
  }

  void _message(String value) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _glowCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: blue.withOpacity(0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.13),
            blurRadius: 18,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _stat({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: cyan, size: 27),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: muted,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _connectionButton() {
    return Container(
      width: 260,
      height: 260,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: cyan.withOpacity(0.75),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.35),
            blurRadius: 35,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            colors: [
              Color(0xFF164D91),
              Color(0xFF0B1930),
            ],
          ),
          border: Border.all(
            color: blue,
            width: 3,
          ),
        ),
        child: const Center(
          child: Text(
            'P',
            style: TextStyle(
              color: Colors.white,
              fontSize: 112,
              fontWeight: FontWeight.w900,
              shadows: [
                Shadow(
                  color: blue,
                  blurRadius: 25,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            const Icon(
              Icons.workspace_premium,
              color: gold,
              size: 42,
            ),
            const SizedBox(height: 4),
            const Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'PrimeNet ',
                      style: TextStyle(color: Colors.white),
                    ),
                    TextSpan(
                      text: 'VPN',
                      style: TextStyle(color: cyan),
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: 29,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),

            const SizedBox(height: 12),

            Center(
              child: TextButton.icon(
                onPressed: _contactOwner,
                icon: const Icon(
                  Icons.chat,
                  color: Colors.white,
                ),
                label: const Text(
                  'WhatsApp',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFF123D70),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  shape: const StadiumBorder(),
                ),
              ),
            ),

            const SizedBox(height: 35),

            Center(child: _connectionButton()),

            const SizedBox(height: 25),

            const Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.circle,
                    color: Colors.redAccent,
                    size: 15,
                  ),
                  SizedBox(width: 9),
                  Text(
                    'Disconnected',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 7),

            const Center(
              child: Text(
                'VPN connection status',
                style: TextStyle(color: muted),
              ),
            ),

            const SizedBox(height: 25),

            _glowCard(
              child: Row(
                children: [
                  _stat(
                    icon: Icons.speed,
                    label: 'Ping',
                    value: '-- ms',
                  ),
                  _stat(
                    icon: Icons.timer_outlined,
                    label: 'Connection time',
                    value: '00:00',
                  ),
                  _stat(
                    icon: Icons.arrow_downward,
                    label: 'Download',
                    value: '0 KB/s',
                  ),
                  _stat(
                    icon: Icons.arrow_upward,
                    label: 'Upload',
                    value: '0 KB/s',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            _glowCard(
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: cyan,
                    size: 28,
                  ),
                  const SizedBox(width: 13),
                  const Expanded(
                    child: Text(
                      'Need help with your connection or account?',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _contactOwner,
                    icon: const Icon(
                      Icons.arrow_forward_ios,
                      color: cyan,
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
