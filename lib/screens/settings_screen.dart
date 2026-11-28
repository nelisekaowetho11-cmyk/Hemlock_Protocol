
import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color background = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color muted = Color(0xFF8FA5C2);

  bool _darkMode = true;
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _payloadController =
      TextEditingController();

  final List<String> _servers = [
    'United Kingdom 🇬🇧',
    'United States 🇺🇸',
    'Germany 🇩🇪',
    'Brazil 🇧🇷',
    'Turkey 🇹🇷',
    'Netherlands 🇳🇱',
    'France 🇫🇷',
    'Canada 🇨🇦',
  ];

  @override
  void dispose() {
    _hostController.dispose();
    _payloadController.dispose();
    super.dispose();
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 22),
      child: Text(
        title,
        style: const TextStyle(
          color: blue,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: ListTile(
        leading: Icon(icon, color: blue),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            color: muted,
            fontSize: 11,
          ),
        ),
        trailing: trailing ??
            const Icon(
              Icons.chevron_right,
              color: muted,
            ),
        onTap: onTap,
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String hint,
  ) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: muted),
        filled: true,
        fillColor: const Color(0xFF071224),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  void _showServers() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      builder: (context) {
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Text(
                'Available Servers',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              ..._servers.map(
                (server) => ListTile(
                  leading: const Icon(
                    Icons.public,
                    color: blue,
                  ),
                  title: Text(
                    server,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAbout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'PrimeNet VPN',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'PrimeNet VPN is a VPN application project.\n\n'
          'Created by Mdunge Neliseka and '
          'Ramatswana Mukhethwa.',
          style: TextStyle(
            color: muted,
            height: 1.6,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Close',
              style: TextStyle(color: blue),
            ),
          ),
        ],
      ),
    );
  }

  void _generatePayload() {
    final host = _hostController.text.trim();

    if (host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a host first.'),
        ),
      );
      return;
    }

    _payloadController.text =
        'CONNECT [host_port] [protocol][crlf]'
        'Host: $host[crlf][crlf]';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Settings',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Customize your PrimeNet VPN experience',
              style: TextStyle(
                color: muted,
                fontSize: 12,
              ),
            ),

            _sectionTitle('APPEARANCE'),

            _settingsTile(
              icon: Icons.dark_mode_outlined,
              title: 'Dark Mode',
              subtitle: _darkMode
                  ? 'Dark appearance selected'
                  : 'Light appearance selected',
              trailing: Switch(
                value: _darkMode,
                activeThumbColor: blue,
                onChanged: (value) {
                  setState(() {
                    _darkMode = value;
                  });
                },
              ),
            ),

            _sectionTitle('TOOLS'),

            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.build, color: blue),
                      SizedBox(width: 10),
                      Text(
                        'Payload Generator',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _textField(
                    _hostController,
                    'Enter host (example.com)',
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    _payloadController,
                    'Generated payload',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _generatePayload,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Generate Payload'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: blue,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Basic HTTP CONNECT payload template.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),

            _sectionTitle('SERVERS'),

            _settingsTile(
              icon: Icons.public,
              title: 'Server Lists',
              subtitle: 'View available server locations',
              onTap: _showServers,
            ),

            _sectionTitle('INFORMATION'),

            _settingsTile(
              icon: Icons.info_outline,
              title: 'About PrimeNet VPN',
              subtitle: 'App information and creators',
              onTap: _showAbout,
            ),

            const SizedBox(height: 25),

            const Center(
              child: Column(
                children: [
                  Icon(
                    Icons.shield,
                    color: blue,
                    size: 35,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'PrimeNet VPN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 7),
                  Text(
                    'Created by Mdunge Neliseka and\n'
                    'Ramatswana Mukhethwa',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
                      height: 1.6,
                    ),
                  ),
                  SizedBox(height: 15),
                  Text(
                    'PRIMENET VPN',
                    style: TextStyle(
                      color: blue,
                      fontSize: 10,
                      letterSpacing: 2,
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
