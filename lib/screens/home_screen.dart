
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
  static const Color muted = Color(0xFF8FA5C2);

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _refresh() async {
    _showMessage('Panel synchronization is not connected yet.');
  }

  Future<void> _contactSeller() async {
    final url = Uri.parse('https://wa.me/27728582891');

    try {
      final launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        _showMessage('Could not open WhatsApp.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open WhatsApp.');
      }
    }
  }

  void _showUpdateMessage() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'PrimeNet Updates',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Thank you for buying from us. '
          'If you want to buy again or are having a problem, '
          'contact us on WhatsApp 0728582891.',
          style: TextStyle(
            color: Colors.white70,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CLOSE'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _contactSeller();
            },
            icon: const Icon(Icons.chat),
            label: const Text('CONTACT'),
          ),
        ],
      ),
    );
  }

  void _connectionPressed() {
    _showMessage(
      'VPN engine is not connected yet. '
      'Connection will be enabled after native VPN integration.',
    );
  }

  Widget _trafficCard({
    required IconData icon,
    required String title,
  }) {
    return Expanded(
      child: Container(
        height: 106,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withOpacity(0.07),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: blue, size: 23),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const Spacer(),
            const Text(
              '0 B/s',
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _connectionButton() {
    return InkWell(
      onTap: _connectionPressed,
      customBorder: const CircleBorder(),
      child: Container(
        width: 250,
        height: 250,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: blue.withOpacity(0.70),
            width: 4,
          ),
        ),
        child: Center(
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF173C70),
                  Color(0xFF0B1930),
                ],
              ),
              border: Border.all(
                color: blue.withOpacity(0.55),
                width: 3,
              ),
            ),
            child: const Center(
              child: Text(
                'P',
                style: TextStyle(
                  color: blue,
                  fontSize: 112,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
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
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'PrimeNet VPN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _refresh,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: blue,
                    size: 34,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 27),

            InkWell(
              onTap: _showUpdateMessage,
              borderRadius: BorderRadius.circular(19),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 22,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF102B4C),
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(
                    color: blue.withOpacity(0.24),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      color: blue,
                      size: 30,
                    ),
                    SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PrimeNet Updates',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 7),
                          Text(
                            "Tap here for instructions and what's new.",
                            style: TextStyle(
                              color: muted,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: muted,
                      size: 30,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 65),

            Center(child: _connectionButton()),

            const SizedBox(height: 48),

            const Center(
              child: Text(
                'DISCONNECTED',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ),

            const SizedBox(height: 12),

            const Center(
              child: Text(
                'Disconnected / Tap to connect',
                style: TextStyle(
                  color: muted,
                  fontSize: 15,
                ),
              ),
            ),

            const SizedBox(height: 65),

            Row(
              children: [
                _trafficCard(
                  icon: Icons.arrow_downward_rounded,
                  title: 'Download',
                ),
                const SizedBox(width: 16),
                _trafficCard(
                  icon: Icons.arrow_upward_rounded,
                  title: 'Upload',
                ),
              ],
            ),

            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}
