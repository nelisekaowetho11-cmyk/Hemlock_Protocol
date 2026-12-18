
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color navy = Color(0xFF071224);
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
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF122F55),
            Color(0xFF09172D),
            Color(0xFF102B50),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: blue.withOpacity(0.65),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.16),
            blurRadius: 22,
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
          Icon(icon, color: cyan, size: 25),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: muted,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _connectionButton() {
    return Container(
      width: 255,
      height: 255,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: cyan.withOpacity(0.9),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: cyan.withOpacity(0.22),
            blurRadius: 40,
            spreadRadius: 7,
          ),
          BoxShadow(
            color: blue.withOpacity(0.2),
            blurRadius: 65,
            spreadRadius: 12,
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: blue.withOpacity(0.85),
            width: 2,
          ),
          gradient: const RadialGradient(
            colors: [
              Color(0xFF174E91),
              Color(0xFF102B50),
              Color(0xFF071224),
            ],
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: cyan.withOpacity(0.45),
              width: 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.workspace_premium,
                color: gold,
                size: 49,
              ),
              const Padding(
                padding: EdgeInsets.only(top: 55),
                child: Text(
                  'P',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 112,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    shadows: [
                      Shadow(
                        color: cyan,
                        blurRadius: 25,
                      ),
                      Shadow(
                        color: blue,
                        blurRadius: 40,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: Stack(
        children: [
          Positioned(
            top: 90,
            left: -100,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: blue.withOpacity(0.07),
                boxShadow: [
                  BoxShadow(
                    color: blue.withOpacity(0.12),
                    blurRadius: 100,
                    spreadRadius: 30,
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              children: [
                const Center(
                  child: Icon(
                    Icons.workspace_premium,
                    color: gold,
                    size: 43,
                  ),
                ),

                const SizedBox(height: 3),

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
                      letterSpacing: 0.5,
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                Center(
                  child: OutlinedButton.icon(
                    onPressed: _contactOwner,
                    icon: const Icon(
                      Icons.chat,
                      color: Colors.white,
                      size: 18,
                    ),
                    label: const Text(
                      'WhatsApp',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFF123D70),
                      side: BorderSide(
                        color: cyan.withOpacity(0.55),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 23,
                        vertical: 11,
                      ),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),

                const SizedBox(height: 35),

                Center(child: _connectionButton()),

                const SizedBox(height: 26),

                const Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.circle,
                        color: Colors.redAccent,
                        size: 13,
                      ),
                      SizedBox(width: 9),
                      Text(
                        'Disconnected',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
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
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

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

                const SizedBox(height: 20),

                _glowCard(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: cyan,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Need help with your connection or account?',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _contactOwner,
                        icon: const Icon(
                          Icons.arrow_forward_ios,
                          color: cyan,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 25),

                const Center(
                  child: Text(
                    'Created by Neliseka Mdunge',
                    style: TextStyle(
                      color: cyan,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
