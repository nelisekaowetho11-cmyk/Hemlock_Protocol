
import 'package:flutter/material.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const Color navy = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color cyan = Color(0xFF00C8FF);
  static const Color gold = Color(0xFFD3AB4B);
  static const Color muted = Color(0xFF8FA5C2);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      appBar: AppBar(
        backgroundColor: navy,
        elevation: 0,
        title: const Text(
          'PrimeNet Guide',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF102B4C), panel],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: blue.withOpacity(0.35),
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.menu_book_rounded, color: cyan, size: 34),
                  SizedBox(height: 14),
                  Text(
                    'Welcome to PrimeNet VPN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Everything you need to know about using your VPN app.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('GETTING STARTED'),
            _GuideCard(
              number: '01',
              icon: Icons.vpn_key_rounded,
              title: 'Activate your account',
              description:
                  'Open Settings, find Trial Code, enter the code provided by the owner and submit it. Your account must be valid and linked to your device.',
            ),
            _GuideCard(
              number: '02',
              icon: Icons.wifi_rounded,
              title: 'Connect to PrimeNet',
              description:
                  'Return to Home and use the connection button when your account and VPN profile are ready. Android may ask you to approve the VPN connection.',
            ),
            _GuideCard(
              number: '03',
              icon: Icons.power_settings_new_rounded,
              title: 'Disconnect',
              description:
                  'Return to Home and use the connection button to disconnect when you have finished using the VPN.',
            ),
            const SizedBox(height: 20),
            const _SectionTitle('ACCOUNT & UPDATES'),
            _GuideCard(
              number: '04',
              icon: Icons.data_usage_rounded,
              title: 'Check your account',
              description:
                  'Open Settings to find your Device ID and account options. Expiry and data usage details appear when they are successfully received from the panel.',
            ),
            _GuideCard(
              number: '05',
              icon: Icons.system_update_rounded,
              title: 'Update PrimeNet VPN',
              description:
                  'Open Settings and select Update VPN. Check for a newer version and follow the download instructions. Android may ask you to confirm installation.',
            ),
            _GuideCard(
              number: '06',
              icon: Icons.support_agent_rounded,
              title: 'Contact support',
              description:
                  'Use Contact Owner in Settings or the WhatsApp contact button on Home if you need assistance.',
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: gold.withOpacity(0.45),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: gold, size: 23),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Keep your activation code private. Your Device ID identifies your app installation and may be needed when requesting support.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 13,
                        height: 1.5,
                      ),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: GuideScreen.cyan,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
  });

  final String number;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GuideScreen.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GuideScreen.blue.withOpacity(0.16),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: GuideScreen.blue.withOpacity(0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: GuideScreen.cyan,
              size: 23,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$number  $title',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  description,
                  style: const TextStyle(
                    color: GuideScreen.muted,
                    fontSize: 13,
                    height: 1.5,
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
