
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
  static const Color navy = Color(0xFF020B25);
  static const Color panel = Color(0xFF08265B);
  static const Color blue = Color(0xFF087BFF);
  static const Color cyan = Color(0xFF00D9FF);
  static const Color gold = Color(0xFFFFB900);
  static const Color muted = Color(0xFF9CB9E5);

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';
  static const String whatsappUrl =
      'https://wa.me/27728582891';

  bool _loading = false;
  bool _activated = false;
  bool _hasUnreadMessage = false;

  String _deviceId = '';
  String _customMessage = '';
  String _connectionTime = '00:00:00';

  final String _download = '--';
  final String _upload = '--';

  Color get _glowColor => _loading ? gold : blue;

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
      final responseBody =
          await response.transform(utf8.decoder).join();

      if (responseBody.isEmpty) return {};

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

    final status =
        (account['status'] ?? response['status'] ?? '')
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
      if (mounted) _showMessage('Turn ON Mobile Data.');
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to connect to PrimeNet. Please try again.',
        );
      }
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
          'Your device is not activated yet. '
          'Try to contact the owner.',
        );
        return;
      }

      _showMessage(
        'Your device is activated, but the VPN engine '
        'is not configured yet.',
      );
    } on SocketException {
      if (mounted) _showMessage('Turn ON Mobile Data.');
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to verify your device. Please try again.',
        );
      }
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: cyan.withValues(alpha: 0.4),
            ),
          ),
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
    try {
      await launchUrl(
        Uri.parse(whatsappUrl),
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
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 25),
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildConnectionPanel(),
              const SizedBox(height: 18),
              _buildStatistics(),
              const SizedBox(height: 18),
              _buildActivationCard(),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'Created by Neliseka Mdunge',
                  style: TextStyle(
                    color: cyan.withValues(alpha: 0.8),
                    fontSize: 11,
                    letterSpacing: 0.5,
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
    return Column(
      children: [
        Row(
          children: [
            const Spacer(),
            const Icon(
              Icons.workspace_premium_rounded,
              color: gold,
              size: 42,
            ),
            const Spacer(),
            Stack(
              children: [
                IconButton(
                  onPressed: _openNotifications,
                  icon: const Icon(
                    Icons.notifications_rounded,
                    color: Colors.white,
                    size: 26,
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
        ),
        const Text.rich(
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
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Contact the owner',
          style: TextStyle(
            color: cyan,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 9),
        InkWell(
          onTap: _contactSeller,
          borderRadius: BorderRadius.circular(25),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 17,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF073D70),
                  Color(0xFF071B43),
                ],
              ),
              borderRadius: BorderRadius.circular(25),
              border: Border.all(
                color: cyan.withValues(alpha: 0.5),
              ),
              boxShadow: [
                BoxShadow(
                  color: blue.withValues(alpha: 0.25),
                  blurRadius: 12,
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.chat_rounded,
                  color: Color(0xFF25D366),
                  size: 19,
                ),
                SizedBox(width: 8),
                Text(
                  'WhatsApp',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionPanel() {
    final glow = _glowColor;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0B3678),
            Color(0xFF061B48),
            Color(0xFF03102F),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(27),
        border: Border.all(
          color: glow.withValues(alpha: 0.75),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: glow.withValues(alpha: 0.22),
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
              fontWeight: FontWeight.bold,
              letterSpacing: 2.2,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 24),

          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  glow.withValues(alpha: 0.65),
                  const Color(0xFF06418B),
                  const Color(0xFF020D2B),
                ],
                stops: const [0, 0.55, 1],
              ),
              border: Border.all(
                color: glow,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: 0.65),
                  blurRadius: _loading ? 38 : 25,
                  spreadRadius: _loading ? 7 : 3,
                ),
              ],
            ),
            child: Center(
              child: _loading
                  ? const SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(
                        color: gold,
                        strokeWidth: 4,
                      ),
                    )
                  : const Text(
                      'P',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 92,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 22),

          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            style: TextStyle(
              color: _loading ? gold : Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
            child: Text(
              _loading ? 'Checking...' : 'Disconnected',
            ),
          ),

          const SizedBox(height: 8),

          Text(
            _activated
                ? 'Device activated'
                : 'Device not activated',
            style: const TextStyle(
              color: muted,
              fontSize: 14,
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 57,
            child: ElevatedButton(
              onPressed: _loading ? null : _onConnectPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                disabledBackgroundColor: gold.withValues(alpha: 0.7),
                foregroundColor: Colors.white,
                elevation: 8,
                shadowColor: blue.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
              ),
              child: _loading
                  ? const Text(
                      'PLEASE WAIT...',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                      ),
                    )
                  : const Text(
                      'CONNECT',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        fontSize: 16,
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0A3470),
            Color(0xFF061B43),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: cyan.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.16),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CONNECTION STATISTICS',
            style: TextStyle(
              color: muted,
              fontWeight: FontWeight.bold,
              fontSize: 12,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 20),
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
          const SizedBox(height: 22),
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
          size: 27,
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
                  fontSize: 10,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivationCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0A3470),
            Color(0xFF061A40),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cyan.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.vpn_key_rounded,
            color: cyan,
            size: 30,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Device activation',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _activated
                      ? 'Your device is activated.'
                      : 'Your device is not activated yet. '
                          'Contact the owner for assistance.',
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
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
