
import 'package:flutter/material.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  static const Color background = Color(0xFF071224);
  static const Color panel = Color(0xFF101F36);
  static const Color blue = Color(0xFF168CFF);
  static const Color muted = Color(0xFF8FA5C2);

  Widget _statCard(
    IconData icon,
    String title,
    String value,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: blue, size: 21),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  color: muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              color: muted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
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
              'Activity',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'Your VPN connection statistics',
              style: TextStyle(
                color: muted,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 25),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    color: blue,
                    size: 36,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'CONNECTED TIME',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      letterSpacing: 1.4,
                    ),
                  ),
                  SizedBox(height: 10),
                  Text(
                    '--:--:--',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Waiting for a VPN connection',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: _statCard(
                    Icons.speed,
                    'PING',
                    '-- ms',
                    'Live latency',
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: _statCard(
                    Icons.cloud_download_outlined,
                    'DOWNLOADED',
                    '--',
                    'Total received',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 13),

            Row(
              children: [
                Expanded(
                  child: _statCard(
                    Icons.cloud_upload_outlined,
                    'UPLOADED',
                    '--',
                    'Total sent',
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: _statCard(
                    Icons.data_usage,
                    'TOTAL DATA',
                    '--',
                    'Upload + download',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 22),

            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CONNECTION INFORMATION',
                    style: TextStyle(
                      color: blue,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  SizedBox(height: 18),
                  _InfoRow(
                    label: 'Connection status',
                    value: 'Disconnected',
                  ),
                  Divider(color: Colors.white12, height: 25),
                  _InfoRow(
                    label: 'Selected server',
                    value: 'Not selected',
                  ),
                  Divider(color: Colors.white12, height: 25),
                  _InfoRow(
                    label: 'Active account',
                    value: 'Not selected',
                  ),
                  Divider(color: Colors.white12, height: 25),
                  _InfoRow(
                    label: 'Connection engine',
                    value: 'Not connected',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            const Text(
              'Live statistics will appear here when the VPN engine '
              'is connected and reporting real measurements.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: muted,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF8FA5C2),
              fontSize: 12,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
