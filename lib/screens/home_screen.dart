
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sing_box/sing_box.dart';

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

  static const String panelUrl = 'https://primenet-vpn.onrender.com';
  static const String whatsappUrl = 'https://wa.me/27728582891';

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
  StreamSubscription<SingBoxConnectionStatus>? _statusSubscription;
  StreamSubscription<SingBoxConnectionStats>? _statsSubscription;
  StreamSubscription<SingBoxConnectionState>? _stateSubscription;

  Color get _glowColor {
    if (_loading) return orange;
    if (_connectionStatus == 'Connected') return cyan;
    return blue;
  }

  @override
  void initState() {
    super.initState();

    _listenToVpnEngine();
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

  void _listenToVpnEngine() {
    if (!SingBox.instance.isInitialized) {
      return;
    }

    _statusSubscription =
        SingBox.instance.watchConnectionStatus().listen((status) {
      if (!mounted) return;

      setState(() {
        switch (status) {
          case SingBoxConnectionStatus.disconnected:
            _connectionStatus = 'Disconnected';
            _connectionTime = '00:00:00';
            _download = '--';
            _upload = '--';
            break;
          case SingBoxConnectionStatus.connecting:
            _connectionStatus = 'Connecting...';
            break;
          case SingBoxConnectionStatus.connected:
            _connectionStatus = 'Connected';
            break;
          case SingBoxConnectionStatus.disconnecting:
            _connectionStatus = 'Disconnecting...';
            break;
        }
      });
    });

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen((stats) {
      if (!mounted) return;

      setState(() {
        _download = _formatRate(stats.downloadSpeed);
        _upload = _formatRate(stats.uploadSpeed);
        _connectionTime = _formatDuration(stats.duration);
      });
    });

    _stateSubscription =
        SingBox.instance.watchConnectionState().listen((state) {
      if (!mounted) return;

      final error = state.error;
      if (error != null && error.toString().isNotEmpty) {
        _showMessage(error.toString());
      }
    });
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();
    super.dispose();
  }

  String _formatRate(num bytesPerSecond) {
    if (bytesPerSecond < 1024) {
      return '${bytesPerSecond.toStringAsFixed(0)} B/s';
    }

    if (bytesPerSecond < 1024 * 1024) {
      return '${(bytesPerSecond / 1024).toStringAsFixed(1)} KB/s';
    }

    return '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes =
        (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds =
        (duration.inSeconds % 60).toString().padLeft(2, '0');

    return '$hours:$minutes:$seconds';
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

  bool _isAccountActivated(Map<String, dynamic> response) {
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
    } catch (_) {
      if (!silent && mounted) {
        _showMessage(
          'Unable to connect to PrimeNet. Please try again.',
        );
      }
    } finally {
      _checkingMessages = false;
    }
  }

  List<String> _readAlpn(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString()).toList();
    }

    if (value is String && value.trim().isNotEmpty) {
      return value
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    return [];
  }

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> config,
  ) {
    final protocol =
        (config['protocol'] ?? '').toString().toLowerCase();

    final server = (config['server'] ?? '').toString().trim();
    final port = int.tryParse('${config['port'] ?? ''}');
    final secret = (config['secret'] ?? '').toString().trim();

    if (server.isEmpty ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        secret.isEmpty) {
      throw Exception('The VPN server configuration is incomplete.');
    }

    // Do not silently bypass a configured proxy or custom payload.
    final proxyEnabled = config['proxy'] == true;
    final proxyAddress =
        (config['proxy_address'] ?? '').toString().trim();
    final payload =
        (config['payload'] ?? '').toString().trim();

    if (proxyEnabled || proxyAddress.isNotEmpty || payload.isNotEmpty) {
      throw Exception(
        'This profile requires a proxy or custom payload. '
        'That connection format must be mapped before it can be used. '
        'PrimeNet has not ignored these settings.',
      );
    }

    final outbound = <String, dynamic>{
      'type': protocol == 'ss' ? 'shadowsocks' : protocol,
      'tag': 'primenet-server',
      'server': server,
      'server_port': port,
    };

    switch (protocol) {
      case 'vless':
        outbound['uuid'] = secret;
        break;

      case 'vmess':
        outbound['uuid'] = secret;
        outbound['security'] =
            (config['cipher'] ?? 'auto').toString();
        outbound['alter_id'] =
            int.tryParse('${config['alter_id'] ?? 0}') ?? 0;
        break;

      case 'trojan':
        outbound['password'] = secret;
        break;

      case 'shadowsocks':
      case 'ss':
        final method =
            (config['method'] ?? '').toString().trim();

        if (method.isEmpty) {
          throw Exception(
            'The Shadowsocks encryption method is missing.',
          );
        }

        outbound['method'] = method;
        outbound['password'] = secret;
        break;

      default:
        throw Exception('Unsupported VPN protocol: $protocol');
    }

    final security =
        (config['security'] ?? 'none').toString().toLowerCase();

    if (security == 'tls' || security == 'reality') {
      final sni = (config['sni'] ?? '').toString().trim();

      final tls = <String, dynamic>{
        'enabled': true,
      };

      if (sni.isNotEmpty) {
        tls['server_name'] = sni;
      }

      final alpn = _readAlpn(config['alpn']);
      if (alpn.isNotEmpty) {
        tls['alpn'] = alpn;
      }

      final fingerprint =
          (config['fingerprint'] ?? '').toString().trim();

      if (fingerprint.isNotEmpty) {
        tls['utls'] = {
          'enabled': true,
          'fingerprint': fingerprint,
        };
      }

      if (security == 'reality') {
        final publicKey =
            (config['public_key'] ?? '').toString().trim();

        final shortId =
            (config['short_id'] ?? '').toString().trim();

        if (publicKey.isEmpty) {
          throw Exception(
            'The Reality public key is missing.',
          );
        }

        tls['utls'] ??= {
          'enabled': true,
          'fingerprint': fingerprint.isEmpty
              ? 'chrome'
              : fingerprint,
        };

        tls['reality'] = {
          'enabled': true,
          'public_key': publicKey,
          if (shortId.isNotEmpty) 'short_id': shortId,
        };
      }

      outbound['tls'] = tls;
    } else if (security != 'none' && security.isNotEmpty) {
      throw Exception('Unsupported security setting: $security');
    }

    final transport =
        (config['transport'] ?? 'tcp').toString().toLowerCase();

    if (transport == 'ws') {
      final path = (config['path'] ?? '').toString();
      final host = (config['host'] ?? '').toString().trim();

      outbound['transport'] = {
        'type': 'ws',
        if (path.isNotEmpty) 'path': path,
        if (host.isNotEmpty)
          'headers': {'Host': host},
      };
    } else if (transport == 'grpc') {
      final serviceName =
          (config['service_name'] ?? '').toString();

      outbound['transport'] = {
        'type': 'grpc',
        if (serviceName.isNotEmpty)
          'service_name': serviceName,
      };
    } else if (transport == 'httpupgrade') {
      final path = (config['path'] ?? '').toString();
      final host = (config['host'] ?? '').toString().trim();

      outbound['transport'] = {
        'type': 'httpupgrade',
        if (path.isNotEmpty) 'path': path,
        if (host.isNotEmpty) 'host': host,
      };
    } else if (transport == 'tcp' || transport.isEmpty) {
      // TCP is the default transport. No extra block is needed.
    } else if (transport == 'xhttp') {
      throw Exception(
        'XHTTP requires the sing-box-lx core. '
        'The current app build must be switched to that core first.',
      );
    } else {
      throw Exception('Unsupported transport: $transport');
    }

    final flow = (config['flow'] ?? '').toString().trim();

    if (protocol == 'vless' && flow.isNotEmpty) {
      outbound['flow'] = flow;
    }

    if (config['mux'] == true) {
      outbound['multiplex'] = {
        'enabled': true,
      };
    }

    return outbound;
  }

  Future<void> _onConnectPressed() async {
    if (_loading) return;

    if (!SingBox.instance.isInitialized) {
      _showMessage(
        'The VPN engine did not initialize. Please rebuild the app.',
      );
      return;
    }

    if (SingBox.instance.status.isActive) {
      setState(() {
        _loading = true;
        _connectionStatus = 'Disconnecting...';
      });

      try {
        await SingBox.instance.disconnect();
        await SingBox.instance.waitForStatus(
          SingBoxConnectionStatus.disconnected,
          timeout: const Duration(seconds: 15),
        );

        if (mounted) {
          setState(() {
            _connectionStatus = 'Disconnected';
            _connectionTime = '00:00:00';
            _download = '--';
            _upload = '--';
          });
        }
      } catch (error) {
        if (mounted) {
          _showMessage(
            error.toString().replaceFirst('Exception: ', ''),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _loading = false);
        }
      }

      return;
    }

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

      setState(() => _connectionStatus = 'Preparing VPN...');

      final outbound = _buildOutbound(config);

      final outboundJson = jsonEncode(outbound);

      // Validate the configuration before asking Android to start the VPN.
      final validationError =
          await SingBox.instance.validateConfig(outboundJson);

      if (validationError != null) {
        throw Exception(validationError);
      }

      setState(() => _connectionStatus = 'Connecting...');

      await SingBox.instance.connect(
        outboundJson,
        timeout: const Duration(seconds: 45),
      );

      await SingBox.instance.waitForStatus(
        SingBoxConnectionStatus.connected,
        timeout: const Duration(seconds: 15),
      );

      if (!SingBox.instance.isConnected) {
        throw Exception(
          'The VPN engine did not confirm the connection.',
        );
      }

      if (mounted) {
        setState(() => _connectionStatus = 'Connected');
        _showMessage('PrimeNet VPN connected.');
      }
    } on SocketException {
      if (mounted) {
        setState(() => _connectionStatus = 'Disconnected');
        _showMessage('Turn ON Mobile Data.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _connectionStatus = 'Disconnected';
        });

        _showMessage(
          error.toString().replaceFirst('Exception: ', ''),
        );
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
    final connected = _connectionStatus == 'Connected';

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
                  : Icon(
                      connected
                          ? Icons.power_settings_new_rounded
                          : Icons.shield_rounded,
                      color: Colors.white,
                      size: 95,
                    ),
            ),
          ),
        ),
        const SizedBox(height: 27),
        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 300),
          style: TextStyle(
            color: _loading
                ? orange
                : connected
                    ? cyan
                    : Colors.white,
            fontSize: 27,
            fontWeight: FontWeight.w900,
          ),
          child: Text(_connectionStatus),
        ),
        const SizedBox(height: 9),
        Text(
          _activated ? 'Device activated' : 'Device not activated',
          style: const TextStyle(color: muted, fontSize: 15),
        ),
        const SizedBox(height: 12),
        Text(
          _loading
              ? 'Please wait'
              : connected
                  ? 'Tap the circle to disconnect'
                  : 'Tap the circle to connect',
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
