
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

  // These values must be supplied by the panel API.
  // Do not display invented expiry information.
  static const String expiryDays = 'NOT';
  static const String expiryLabel = 'SET';
  static const String expiryTime = '--:--';

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: panel,
      ),
    );
  }

  Future<void> _contactSeller() async {
    final Uri url = Uri.parse(
      'https://wa.me/27728582891',
    );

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

  void _showPurchaseMessage() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'Thank You!',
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
            label: const Text('CONTACT SELLER'),
          ),
        ],
      ),
    );
  }

  void _connectionPressed() {
    _showMessage(
      'VPN connection will be enabled after the real VPN engine is integrated.',
    );
  }

  Widget _buildTrafficCard({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: Colors.white.withOpacity(0.06),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: blue, size: 19),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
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

  Widget _buildExpiryIndicator() {
    return Column(
      children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0D1D35),
            border: Border.all(
              color: blue,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: blue.withOpacity(0.18),
                blurRadius: 22,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  expiryDays,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  expiryLabel,
                  style: const TextStyle(
                    color: blue,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 9),
        Text(
          expiryTime,
          style: const TextStyle(
            color: muted,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          children: [
            const Text(
              'PrimeNet VPN',
              style: TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),

            const SizedBox(height: 18),

            InkWell(
              onTap: _showPurchaseMessage,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF102B4C),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: blue.withOpacity(0.25),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      color: blue,
                      size: 23,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PrimeNet Notification',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap here to view your message.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      color: muted,
                      size: 15,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 28),

            Center(child: _buildExpiryIndicator()),

            const SizedBox(height: 28),

            Center(
              child: InkWell(
                onTap: _connectionPressed,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 218,
                  height: 218,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF0D1D35),
                    border: Border.all(
                      color: blue.withOpacity(0.65),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: blue.withOpacity(0.20),
                        blurRadius: 35,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 174,
                      height: 174,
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
                          color: blue.withOpacity(0.5),
                          width: 2,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          'P',
                          style: TextStyle(
                            color: blue,
                            fontSize: 100,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            const Center(
              child: Text(
                'DISCONNECTED',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ),

            const SizedBox(height: 8),

            const Center(
              child: Text(
                'Disconnected / Tap to connect',
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                ),
              ),
            ),

            const SizedBox(height: 32),

            Row(
              children: [
                _buildTrafficCard(
                  icon: Icons.arrow_downward_rounded,
                  title: 'Download',
                  value: '0 B/s',
                ),
                const SizedBox(width: 13),
                _buildTrafficCard(
                  icon: Icons.arrow_upward_rounded,
                  title: 'Upload',
                  value: '0 B/s',
                ),
              ],
            ),

            const SizedBox(height: 24),

            const Center(
              child: Text(
                'PRIMENET VPN',
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  letterSpacing: 3,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
