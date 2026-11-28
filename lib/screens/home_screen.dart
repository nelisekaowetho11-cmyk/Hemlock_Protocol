
import 'package:flutter/material.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Add your PrimeNet panel API address here later.
  static const String panelApiBaseUrl = '';

  static const Color background = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color muted = Color(0xFF8FA5C2);

  String selectedServer = 'Select server';
  String selectedConfig = 'Select config';

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: panel,
      ),
    );
  }

  void _refreshPanel() {
    if (panelApiBaseUrl.isEmpty) {
      _showMessage(
        'Panel API is not connected yet. '
        'The panel address will be added here later.',
      );
      return;
    }

    _showMessage('Panel syncing will be enabled when the API is connected.');
  }

  void _showWhatsNew() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          "What's New",
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Tap the refresh button to check for updates.\n\n'
          'New servers, configurations and announcements '
          'published in the PrimeNet panel will appear here '
          'after panel integration.',
          style: TextStyle(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CLOSE'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _refreshPanel();
            },
            child: const Text('REFRESH'),
          ),
        ],
      ),
    );
  }

  void _showServerList() {
    _showEmptyList(
      title: 'Select Server',
      message:
          'Servers published in your PrimeNet panel '
          'will appear here.',
    );
  }

  void _showConfigList() {
    _showEmptyList(
      title: 'Select Config',
      message:
          'Configurations created in your PrimeNet panel '
          'will appear here.',
    );
  }

  void _showEmptyList({
    required String title,
    required String message,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: Icon(
                  Icons.cloud_download_outlined,
                  color: blue,
                  size: 48,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: muted,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _refreshPanel();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('REFRESH'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _connectionPressed() {
    _showMessage(
      'The real VPN engine is not connected yet. '
      'The button will control the actual tunnel after integration.',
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

  Widget _buildSelectionBox({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: blue, size: 19),
                  const SizedBox(width: 7),
                  Text(
                    title,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.keyboard_arrow_down,
                    color: muted,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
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
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          children: [
            // TOP HEADER
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'PrimeNet VPN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh servers and configs',
                  onPressed: _refreshPanel,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: blue,
                    size: 29,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // NOTIFICATION / WHAT'S NEW
            InkWell(
              onTap: _showWhatsNew,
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
                            'PrimeNet Updates',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap here for instructions and what is new.',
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

            const SizedBox(height: 36),

            // CONNECTION CIRCLE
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

            // DOWNLOAD AND UPLOAD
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

            const SizedBox(height: 22),

            // SERVER AND CONFIG BOX
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0B192D),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: Colors.white.withOpacity(0.07),
                ),
              ),
              child: Row(
                children: [
                  _buildSelectionBox(
                    icon: Icons.public,
                    title: 'Servers',
                    value: selectedServer,
                    onTap: _showServerList,
                  ),
                  Container(
                    width: 1,
                    height: 65,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: Colors.white12,
                  ),
                  _buildSelectionBox(
                    icon: Icons.folder_open_outlined,
                    title: 'Configs',
                    value: selectedConfig,
                    onTap: _showConfigList,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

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
