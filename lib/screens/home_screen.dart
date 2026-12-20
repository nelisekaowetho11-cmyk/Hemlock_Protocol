
import 'dart:async';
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
  static const Color orange = Color(0xFFFF8A00);
  static const Color muted = Color(0xFF9CB9E5);

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';

  static const String whatsappUrl =
      'https://wa.me/27728582891';

  bool _loading = false;
  bool _activated = false;
  bool _hasUnreadMessage = false;
  bool _checkingMessages = false;

  String _deviceId = '';
  String _customMessage = '';
  String _connectionTime = '00:00:00';
  String _connectionStatus = 'Disconnected';
  String _download = '--';
  String _upload = '--';

  Timer? _messageTimer;

  Color get _glowColor => _loading ? orange : blue;

  @override
  void initState() {
    super.initState();
    _loadDeviceAndStatus();

    _messageTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (mounted && !_checkingMessages && !_loading) {
          _refreshStatus(silent: true);
        }
      },
    );
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    super.dispose();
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
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client
          .postUrl(Uri.parse('$panelUrl$endpoint'))
          .timeout(const Duration(seconds: 20));

      request.headers.contentType = ContentType.json;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );
      request.write(jsonEncode(body));

      final response = await request.close()
          .timeout(const Duration(seconds: 20));

      final responseBody = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));

      if (responseBody.isEmpty) {
        throw Exception('Empty response from PrimeNet.');
      }

      final decoded = jsonDecode(responseBody);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Invalid PrimeNet response.');
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] == false) {
        throw Exception(
          decoded['message'] ??
              decoded['error'] ??
              'Request failed.',
        );
      }

      return decoded;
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

      setState(() => _deviceId = id);
      await _refreshStatus();
    } catch (_) {
      if (!mounted) return;
      setState(() => _activated = false);
    }
  }

  Future<void> _refreshStatus({bool silent = false}) async {
    if (_deviceId.isEmpty || _checkingMessages) return;

    _checkingMessages = true;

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

      if (message != previousMessage) {
        await prefs.setString(
          'primenet_last_custom_message',
          message,
        );
        await prefs.setBool(
          'primenet_message_read',
          message.isEmpty,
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
      if (!silent && mounted) {
        _showMessage('Turn ON Mobile Data.');
      }
    } catch (error) {
      if (!silent && mounted) {
        _showMessage(
          'Unable to connect to PrimeNet. Please try again.',
        );
      }
    } finally {
      _checkingMessages = false;
    }
  }

  Future<void> _onConnectPressed() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _connectionStatus = 'Checking account...';
    });

    try {
      if (_deviceId.isEmpty) {
        _deviceId = await _getDeviceId();
      }

      final response = await _postJson(
        '/api/client/config',
        {'device_id': _deviceId},
      );

      final active = _isAccountActivated(response);

      if (!mounted) return;

      setState(() => _activated = active);

      if (!active) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('Your device is not activated.');
        return;
      }

      final config = response['config'];

      if (config is! Map<String, dynamic>) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('No valid VPN configuration was returned.');
        return;
      }

      final protocol =
          (config['protocol'] ?? '').toString().toLowerCase();

      const supportedProtocols = {
        'vless',
        'vmess',
        'trojan',
        'shadowsocks',
      };

      if (!supportedProtocols.contains(protocol)) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('Unsupported VPN protocol: $protocol');
        return;
      }

      final server = (config['server'] ?? '').toString().trim();
      final port = int.tryParse('${config['port'] ?? ''}');
      final secret =
          (config['secret'] ?? '').toString().trim();

      if (server.isEmpty ||
          port == null ||
          port < 1 ||
          port > 65535 ||
          secret.isEmpty) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('The VPN configuration is incomplete.');
        return;
      }

      setState(() => _connectionStatus = 'Disconnected');

      _showMessage(
        'Account verified. VPN engine integration is still required '
        'before a tunnel can start.',
      );
    } on SocketException {
      if (mounted) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('Turn ON Mobile Data.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openNotifications() async {
    if (_deviceId.isNotEmpty) {
      await _refreshStatus();
    }

    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('primenet_message_read', true);

    if (!mounted) return;

    setState(() => _hasUnreadMessage = false);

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
      final opened = await launchUrl(
        Uri.parse(whatsappUrl),
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        _showMessage('Unable to open WhatsApp.');
      }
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
              const SizedBox(height: 25),
              _buildConnectionPanel(),
              const SizedBox(height: 22),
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
        SizedBox(
          height: 48,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Center(
                child: Text(
                  'PrimeNet VPN',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 29,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: _openNotifications,
                        icon: const Icon(
                          Icons.notifications_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      if (_hasUnreadMessage)
                        const Positioned(
                          right: 5,
                          top: 5,
                          child: CircleAvatar(
                            radius: 4.5,
                            backgroundColor: Colors.redAccent,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          'Contact the owner',
          style: TextStyle(color: cyan, fontSize: 13),
        ),
        const SizedBox(height: 11),
        InkWell(
          onTap: _contactSeller,
          borderRadius: BorderRadius.circular(25),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 19,
              vertical: 9,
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
                    fontSize: 15,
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

    return Column(
      children: [
        const Text(
          'YOUR CONNECTION',
          style: TextStyle(
            color: muted,
            fontWeight: FontWeight.bold,
            letterSpacing: 2.2,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 27),
        GestureDetector(
          onTap: _loading ? null : _onConnectPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  glow.withValues(alpha: 0.85),
                  const Color(0xFF06418B),
                  const Color(0xFF020D2B),
                ],
                stops: const [0, 0.55, 1],
              ),
              border: Border.all(color: glow, width: 3.5),
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: 0.65),
                  blurRadius: _loading ? 42 : 30,
                  spreadRadius: _loading ? 9 : 4,
                ),
              ],
            ),
            child: Center(
              child: _loading
                  ? const SizedBox(
                      width: 55,
                      height: 55,
                      child: CircularProgressIndicator(
                        color: orange,
                        strokeWidth: 5,
                      ),
                    )
                  : const Text(
                      'P',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 100,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 27),
        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 300),
          style: TextStyle(
            color: _loading ? orange : Colors.white,
            fontSize: 27,
            fontWeight: FontWeight.w900,
          ),
          child: Text(
            _loading ? 'Checking...' : _connectionStatus,
          ),
        ),
        const SizedBox(height: 9),
        Text(
          _activated ? 'Device activated' : 'Device not activated',
          style: const TextStyle(color: muted, fontSize: 15),
        ),
        const SizedBox(height: 12),
        Text(
          _loading ? 'Please wait' : 'Tap the circle to connect',
          style: TextStyle(
            color: _loading ? orange : cyan,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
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
        Icon(icon, color: cyan, size: 27),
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
