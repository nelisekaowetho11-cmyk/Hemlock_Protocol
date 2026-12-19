import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  static const Color muted = Color(0xFF8FA5C2);

  static const String panelUrl = 'https://primenet-vpn.onrender.com';
  static const String whatsappUrl = 'https://wa.me/27728582891';

  bool _loading = false;
  bool _activated = false;
  bool _hasUnreadMessage = false;

  String _deviceId = '';
  String _customMessage = '';
  String _connectionStatus = 'Disconnected';
  String _connectionTime = '00:00:00';
  final String _download = '--';
  final String _upload = '--';

  @override
  void initState() {
    super.initState();
    _loadDeviceAndStatus();
  }

  Future<String> _getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String id = prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      final random = Random.secure();
      final value = List.generate(
        32,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();

      id = 'PN-$value';
      await prefs.setString('primenet_device_id', id);
    }

    return id;
  }

  Future<Map<String, dynamic>> _postJson(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client.postUrl(
        Uri.parse('$panelUrl$endpoint'),
      );

      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));

      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();

      if (responseBody.isEmpty) {
        return {};
      }

      final decoded = jsonDecode(responseBody);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {};
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic> _accountFrom(
    Map<String, dynamic> response,
  ) {
    final account = response['account'];

    if (account is Map<String, dynamic>) {
      return account;
    }

    return response;
  }

  bool _isAccountActivated(
    Map<String, dynamic> response,
  ) {
    final account = _accountFrom(response);

    if (response['activated'] == true ||
        response['is_active'] == true ||
        account['activated'] == true ||
        account['is_active'] == true) {
      return true;
    }

    final status = (account['status'] ?? response['status'] ?? '')
        .toString()
        .toLowerCase();

    return status == 'active' || status == 'activated';
  }

  Future<void> _loadDeviceAndStatus() async {
    try {
      final id = await _getDeviceId();

      if (!mounted) return;

      setState(() {
        _deviceId = id;
      });

      await _refreshStatus();
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _activated = false;
      });
    }
  }

  Future<void> _refreshStatus() async {
    if (_deviceId.isEmpty) return;

    try {
      final response = await _postJson(
        '/api/client/status',
        {'device_id': _deviceId},
      );

      final account = _accountFrom(response);
      final active = _isAccountActivated(response);

      final message = (
        account['custom_message'] ??
        response['custom_message'] ??
        ''
      ).toString().trim();

      final prefs = await SharedPreferences.getInstance();
      final previousMessage =
          prefs.getString('primenet_last_custom_message') ?? '';

      if (message.isNotEmpty && message != previousMessage) {
        await prefs.setString(
          'primenet_last_custom_message',
          message,
        );

        await prefs.setBool(
          'primenet_message_read',
          false,
        );
      }

      final isRead =
          prefs.getBool('primenet_message_read') ?? true;

      if (!mounted) return;

      setState(() {
        _activated = active;
        _customMessage = message;
        _hasUnreadMessage = message.isNotEmpty && !isRead;
      });
    } on SocketException {
      if (!mounted) return;

      _showMessage('Turn ON Mobile Data.');
    } catch (_) {
      if (!mounted) return;

      _showMessage('Unable to connect to PrimeNet. Please try again.');
    }
  }

  Future<void> _onConnectPressed() async {
    if (_loading) return;

    setState(() {
      _loading = true;
    });

    try {
      if (_deviceId.isEmpty) {
        _deviceId = await _getDeviceId();
      }

      final response = await _postJson(
        '/api/client/status',
        {'device_id': _deviceId},
      );

      final active = _isAccountActivated(response);

      if (!mounted) return;

      setState(() {
        _activated = active;
      });

      if (!active) {
        _showMessage(
          'Your device is not activated yet. Try to contact the owner.',
        );
        return;
      }

      _showMessage(
        'Your device is activated, but the VPN engine is not configured yet.',
      );
    } on SocketException {
      if (!mounted) return;
      _showMessage('Turn ON Mobile Data.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Unable to verify your device. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _openNotifications() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('primenet_message_read', true);

    if (!mounted) return;

    setState(() {
      _hasUnreadMessage = false;
    });

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: panel,
          title: const Text(
            'PrimeNet Notifications',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            _customMessage.isEmpty
                ? 'You have no new messages.'
                : _customMessage,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'Close',
                style: TextStyle(color: cyan),
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _contactSeller();
              },
              child: const Text(
                'Contact Seller',
                style: TextStyle(color: blue),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _contactSeller() async {
    final uri = Uri.parse(whatsappUrl);

    try {
      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to open WhatsApp.');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: panel,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: RefreshIndicator(
          color: cyan,
          backgroundColor: panel,
          onRefresh: _refreshStatus,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              _buildHeader(),
              const SizedBox(height: 30),
              _buildConnectionPanel(),
              const SizedBox(height: 22),
              _buildStatistics(),
              const SizedBox(height: 24),
              _buildContactButton(),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'PrimeNet VPN • Premium Connectivity',
                  style: TextStyle(
                    color: muted.withValues(alpha: 0.75),
                    fontSize: 11,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: blue.withValues(alpha: 0.35),
            ),
          ),
          child: const Icon(
            Icons.workspace_premium_rounded,
            color: Color(0xFFD3AB4B),
            size: 29,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PrimeNet VPN',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Welcome back',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Stack(
          children: [
            IconButton(
              onPressed: _openNotifications,
              icon: const Icon(
                Icons.notifications_none_rounded,
                color: Colors.white,
                size: 27,
              ),
            ),
            if (_hasUnreadMessage)
              Positioned(
                right: 9,
                top: 8,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildConnectionPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF102D55),
            panel,
            Color(0xFF0B1A30),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: blue.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.08),
            blurRadius: 25,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          const Text(
            'YOUR CONNECTION',
            style: TextStyle(
              color: muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: 155,
            height: 155,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  blue.withValues(alpha: 0.22),
                  navy,
                ],
              ),
              border: Border.all(
                color: blue.withValues(alpha: 0.55),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: blue.withValues(alpha: 0.15),
                  blurRadius: 30,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: Icon(
              Icons.power_settings_new_rounded,
              size: 76,
              color: _activated ? cyan : muted,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _connectionStatus,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _activated ? 'Device activated' : 'Device not activated',
            style: TextStyle(
              color: _activated ? cyan : muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 23),
          SizedBox(
            width: double.infinity,
            height: 53,
            child: ElevatedButton(
              onPressed: _loading ? null : _onConnectPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                disabledBackgroundColor: blue.withValues(alpha: 0.5),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'CONNECT',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatistics() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CONNECTION STATISTICS',
            style: TextStyle(
              color: muted,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              Expanded(
                child: _statItem(
                  Icons.speed_rounded,
                  'PING',
                  '-- ms',
                ),
              ),
              Expanded(
                child: _statItem(
                  Icons.timer_outlined,
                  'DURATION',
                  _connectionTime,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _statItem(
                  Icons.download_rounded,
                  'DOWNLOAD',
                  _download,
                ),
              ),
              Expanded(
                child: _statItem(
                  Icons.upload_rounded,
                  'UPLOAD',
                  _upload,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(
    IconData icon,
    String title,
    String value,
  ) {
    return Row(
      children: [
        Icon(
          icon,
          color: cyan,
          size: 21,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: muted,
                  fontSize: 9,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContactButton() {
    return SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        onPressed: _contactSeller,
        icon: const Icon(
          Icons.support_agent_rounded,
          color: cyan,
        ),
        label: const Text(
          'CONTACT SELLER',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
            color: cyan.withValues(alpha: 0.45),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
  }
}
