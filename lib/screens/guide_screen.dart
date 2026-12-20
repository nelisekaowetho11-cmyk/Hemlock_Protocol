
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
        centerTitle: false,
        title: const Text(
          'PrimeNet Guide',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 21,
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 18),
            child: Icon(
              Icons.menu_book_rounded,
              color: gold,
              size: 25,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
          children: [
            _buildWelcomeCard(),

            const SizedBox(height: 27),

            const _SectionTitle('GETTING STARTED'),

            _GuideCard(
              number: '01',
              icon: Icons.vpn_key_rounded,
              title: 'Activate your account',
              description:
                  'Open Settings and select Enter Trial Code. Enter the code provided by your seller and submit it. Your code must be valid and your device must meet the activation requirements.',
            ),

            _GuideCard(
              number: '02',
              icon: Icons.wifi_rounded,
              title: 'Connect to PrimeNet',
              description:
                  'Return to Home and use the connection button when your account and VPN configuration are ready. Android may ask you to approve the VPN connection.',
            ),

            _GuideCard(
              number: '03',
              icon: Icons.power_settings_new_rounded,
              title: 'Disconnect',
              description:
                  'When you have finished using the VPN, return to Home and use the connection button to disconnect.',
            ),

            const SizedBox(height: 18),

            const _SectionTitle('ACCOUNT & UPDATES'),

            _GuideCard(
              number: '04',
              icon: Icons.data_usage_rounded,
              title: 'Check your account',
              description:
                  'Open the Usage section to view available account information, data usage and expiry details when successfully received from the panel.',
            ),

            _GuideCard(
              number: '05',
              icon: Icons.system_update_rounded,
              title: 'Update PrimeNet VPN',
              description:
                  'Open Settings and select Update VPN. Tap Check for Updates to look for a published release. If a newer version is available, download the APK and follow Android installation instructions.',
            ),

            _GuideCard(
              number: '06',
              icon: Icons.support_agent_rounded,
              title: 'Contact support',
              description:
                  'Use Contact Owner in Settings or the WhatsApp contact button on Home if you need assistance with your account or application.',
            ),

            const SizedBox(height: 12),

            _buildSecurityCard(),

            const SizedBox(height: 25),

            const Center(
              child: Column(
                children: [
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: gold,
                    size: 27,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'PRIMENET VPN',
                    style: TextStyle(
                      color: gold,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Your connection. Your control.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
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

  Widget _buildWelcomeCard() {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF12375F),
            Color(0xFF102B4C),
            panel,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: blue.withOpacity(0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.10),
            blurRadius: 24,
            spreadRadius: 1,
          ),
        ],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_rounded,
                color: cyan,
                size: 34,
              ),
              Spacer(),
              Icon(
                Icons.auto_awesome_rounded,
                color: gold,
                size: 22,
              ),
            ],
          ),
          SizedBox(height: 18),
          Text(
            'Welcome to',
            style: TextStyle(
              color: muted,
              fontSize: 14,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'PrimeNet VPN',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Everything you need to know about using your VPN app, managing your account and getting support.',
            style: TextStyle(
              color: muted,
              fontSize: 13,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: gold.withOpacity(0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: gold.withOpacity(0.04),
            blurRadius: 15,
          ),
        ],
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_rounded,
            color: gold,
            size: 26,
          ),
          SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep your account secure',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Keep your activation code private. Your Device ID identifies your app installation and may be needed when requesting support. Only share account details with trusted support contacts.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12,
                    height: 1.6,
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 13,
        left: 2,
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              color: GuideScreen.cyan,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: const TextStyle(
              color: GuideScreen.cyan,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ],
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
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: GuideScreen.blue.withOpacity(0.22),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  GuideScreen.blue.withOpacity(0.25),
                  GuideScreen.cyan.withOpacity(0.08),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: GuideScreen.blue.withOpacity(0.18),
              ),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      number,
                      style: const TextStyle(
                        color: GuideScreen.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  style: const TextStyle(
                    color: GuideScreen.muted,
                    fontSize: 12,
                    height: 1.6,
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
