
import 'package:flutter/material.dart';
import '../main.dart' show PrimeNetThemeScope;

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color blue = Color(0xFF168CFF);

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
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: ListTile(
        leading: Icon(icon, color: blue),
        title: Text(
          title,
          style: TextStyle(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        trailing: trailing ??
            Icon(
              Icons.chevron_right,
              color: colors.onSurfaceVariant,
            ),
        onTap: onTap,
      ),
    );
  }

  Widget _textField(
    BuildContext context,
    TextEditingController controller,
    String hint,
  ) {
    final colors = Theme.of(context).colorScheme;

    return TextField(
      controller: controller,
      style: TextStyle(color: colors.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: colors.onSurfaceVariant),
        filled: true,
        fillColor: colors.surface,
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
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                'Available Servers',
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              ..._servers.map(
                (server) => ListTile(
                  leading: const Icon(Icons.public, color: blue),
                  title: Text(
                    server,
                    style: TextStyle(color: colors.onSurface),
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
    final colors = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Text(
          'PrimeNet VPN',
          style: TextStyle(color: colors.onSurface),
        ),
        content: Text(
          'PrimeNet VPN is a VPN application project.\n\n'
          'Created by Mdunge Neliseka and '
          'Ramatswana Mukhethwa.',
          style: TextStyle(
            color: colors.onSurfaceVariant,
            height: 1.6,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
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

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Payload generated successfully.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final themeScope = PrimeNetThemeScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Settings',
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Customize your PrimeNet VPN experience',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 12,
              ),
            ),

            _sectionTitle('APPEARANCE'),

            _settingsTile(
              context: context,
              icon: Icons.dark_mode_outlined,
              title: 'Dark Mode',
              subtitle: themeScope.darkMode
                  ? 'Dark appearance selected'
                  : 'Light appearance selected',
              trailing: Switch(
                value: themeScope.darkMode,
                activeThumbColor: blue,
                onChanged: themeScope.onThemeChanged,
              ),
            ),

            _sectionTitle('TOOLS'),

            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant),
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
                          color: blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _textField(
                    context,
                    _hostController,
                    'Enter host (example.com)',
                  ),
                  const SizedBox(height: 12),
                  _textField(
                    context,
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
                  Text(
                    'Basic HTTP CONNECT payload template.',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),

            _sectionTitle('SERVERS'),

            _settingsTile(
              context: context,
              icon: Icons.public,
              title: 'Server Lists',
              subtitle: 'View available server locations',
              onTap: _showServers,
            ),

            _sectionTitle('INFORMATION'),

            _settingsTile(
              context: context,
              icon: Icons.info_outline,
              title: 'About PrimeNet VPN',
              subtitle: 'App information and creators',
              onTap: _showAbout,
            ),

            const SizedBox(height: 25),

            Center(
              child: Column(
                children: [
                  const Icon(
                    Icons.shield,
                    color: blue,
                    size: 35,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'PrimeNet VPN',
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Created by Mdunge Neliseka and\n'
                    'Ramatswana Mukhethwa',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 15),
                  const Text(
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
