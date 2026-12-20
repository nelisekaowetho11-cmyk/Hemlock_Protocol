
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
  static const Color green = Color(0xFF00D99A);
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
  String _download = '0 Mb/s';
  String _upload = '0 Mb/s';

  Timer? _messageTimer;

  StreamSubscription<SingBoxConnectionStatus>?
      _statusSubscription;

  StreamSubscription<SingBoxConnectionStats>?
      _statsSubscription;

  StreamSubscription<SingBoxConnectionState>?
      _stateSubscription;

  bool get _connected =>
      _connectionStatus == 'Connected';

  Color get _glowColor {
    if (_loading) return orange;
    if (_connected) return cyan;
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
        if (mounted &&
            !_checkingMessages &&
            !_loading) {
          _refreshStatus(silent: true);
        }
      },
    );
  }

  void _listenToVpnEngine() {
    if (!SingBox.instance.isInitialized) return;

    _statusSubscription =
        SingBox.instance.watchConnectionStatus().listen(
      (status) {
        if (!mounted) return;

        setState(() {
          switch (status) {
            case SingBoxConnectionStatus.disconnected:
              _connectionStatus = 'Disconnected';
              _connectionTime = '00:00:00';
              _download = '0 Mb/s';
              _upload = '0 Mb/s';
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
      },
    );

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen(
      (stats) {
        if (!mounted) return;

        setState(() {
          _download = _formatRate(stats.downloadSpeed);
          _upload = _formatRate(stats.uploadSpeed);
          _connectionTime = _formatDuration(stats.duration);
        });
      },
    );

    _stateSubscription =
        SingBox.instance.watchConnectionState().listen(
      (state) {
        if (!mounted) return;

        final error = state.error;

        if (error != null &&
            error.toString().isNotEmpty) {
          _showMessage(error.toString());
        }
      },
    );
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
    final mbps = bytesPerSecond * 8 / 1000000;
    return '${mbps.toStringAsFixed(1)} Mb/s';
  }

  String _formatDuration(Duration duration) {
    final hours =
        duration.inHours.toString().padLeft(2, '0');

    final minutes =
        (duration.inMinutes % 60)
            .toString()
            .padLeft(2, '0');

    final seconds =
        (duration.inSeconds % 60)
            .toString()
            .padLeft(2, '0');

    return '$hours:$minutes:$seconds';
  }

  Future<String> _getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();

    String id =
        prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      final random = Random.secure();

      final value = List.generate(
        32,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();

      id = 'PN-$value';

      await prefs.setString(
        'primenet_device_id',
        id,
      );
    }

    return id;
  }

  Future<Map<String, dynamic>> _postJson(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final client = HttpClient()
      ..connectionTimeout =
          const Duration(seconds: 15);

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
        (account['status'] ??
                response['status'] ??
                '')
            .toString()
            .toLowerCase();

    return status == 'active' ||
        status == 'activated';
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

  Future<void> _refreshStatus({
    bool silent = false,
  }) async {
    if (_deviceId.isEmpty || _checkingMessages) {
      return;
    }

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

      final prefs =
          await SharedPreferences.getInstance();

      final previousMessage =
          prefs.getString(
            'primenet_last_custom_message',
          ) ??
          '';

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
          prefs.getBool('primenet_message_read') ??
              true;

      if (!mounted) return;

      setState(() {
        _activated = active;
        _customMessage = message;

        _hasUnreadMessage =
            message.isNotEmpty && !isRead;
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
      return value
          .map((item) => item.toString())
          .toList();
    }

    if (value is String &&
        value.trim().isNotEmpty) {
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
        (config['protocol'] ?? '')
            .toString()
            .toLowerCase();

    final server =
        (config['server'] ?? '').toString().trim();

    final port =
        int.tryParse('${config['port'] ?? ''}');

    final secret =
        (config['secret'] ?? '').toString().trim();

    if (server.isEmpty ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        secret.isEmpty) {
      throw Exception(
        'The VPN server configuration is incomplete.',
      );
    }

    final proxyEnabled = config['proxy'] == true;

    final proxyAddress =
        (config['proxy_address'] ?? '')
            .toString()
            .trim();

    final payload =
        (config['payload'] ?? '')
            .toString()
            .trim();

    if (proxyEnabled ||
        proxyAddress.isNotEmpty ||
        payload.isNotEmpty) {
      throw Exception(
        'This profile requires a proxy or custom payload. '
        'That connection format must be mapped before use. '
        'PrimeNet has not ignored these settings.',
      );
    }

    final outbound = <String, dynamic>{
      'type': protocol == 'ss'
          ? 'shadowsocks'
          : protocol,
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
            int.tryParse(
              '${config['alter_id'] ?? 0}',
            ) ??
            0;
        break;

      case 'trojan':
        outbound['password'] = secret;
        break;

      case 'shadowsocks':
      case 'ss':
        final method =
            (config['method'] ?? '')
                .toString()
                .trim();

        if (method.isEmpty) {
          throw Exception(
            'The Shadowsocks encryption method is missing.',
          );
        }

        outbound['method'] = method;
        outbound['password'] = secret;
        break;

      default:
        throw Exception(
          'Unsupported VPN protocol: $protocol',
        );
    }

    final security =
        (config['security'] ?? 'none')
            .toString()
            .toLowerCase();

    if (security == 'tls' ||
        security == 'reality') {
      final sni =
          (config['sni'] ?? '').toString().trim();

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
          (config['fingerprint'] ?? '')
              .toString()
              .trim();

      if (fingerprint.isNotEmpty) {
        tls['utls'] = {
          'enabled': true,
          'fingerprint': fingerprint,
        };
      }

      if (security == 'reality') {
        final publicKey =
            (config['public_key'] ?? '')
                .toString()
                .trim();

        final shortId =
            (config['short_id'] ?? '')
                .toString()
                .trim();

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
          if (shortId.isNotEmpty)
            'short_id': shortId,
        };
      }

      outbound['tls'] = tls;
    } else if (security != 'none' &&
        security.isNotEmpty) {
      throw Exception(
        'Unsupported security setting: $security',
      );
    }

    final transport =
        (config['transport'] ?? 'tcp')
            .toString()
            .toLowerCase();

    if (transport == 'ws') {
      final path =
          (config['path'] ?? '').toString();

      final host =
          (config['host'] ?? '').toString().trim();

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
      final path =
          (config['path'] ?? '').toString();

      final host =
          (config['host'] ?? '').toString().trim();

      outbound['transport'] = {
        'type': 'httpupgrade',
        if (path.isNotEmpty) 'path': path,
        if (host.isNotEmpty) 'host': host,
      };
    } else if (transport == 'tcp' ||
        transport.isEmpty) {
      // TCP is the default transport.
    } else if (transport == 'xhttp') {
      throw Exception(
        'XHTTP requires the sing-box-lx core.',
      );
    } else {
      throw Exception(
        'Unsupported transport: $transport',
      );
    }

    final flow =
        (config['flow'] ?? '').toString().trim();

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
            _download = '0 Mb/s';
            _upload = '0 Mb/s';
          });
        }
      } catch (error) {
        if (mounted) {
          _showMessage(
            error.toString().replaceFirst(
              'Exception: ',
              '',
            ),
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

      final active =
          _isAccountActivated(response);

      if (!mounted) return;

      setState(() => _activated = active);

      if (!active) {
        setState(() {
          _connectionStatus = 'Disconnected';
        });

        _showMessage(
          'Your device is not activated.',
        );

        return;
      }

      final config = response['config'];

      if (config is! Map<String, dynamic>) {
        setState(() {
          _connectionStatus = 'Disconnected';
        });

        _showMessage(
          'No valid VPN configuration was returned.',
        );

        return;
      }

      setState(() {
        _connectionStatus = 'Preparing VPN...';
      });

      final outbound = _buildOutbound(config);
      final outboundJson = jsonEncode(outbound);

      final validationError =
          await SingBox.instance.validateConfig(
        outboundJson,
      );

      if (validationError != null) {
        throw Exception(validationError);
      }

      setState(() {
        _connectionStatus = 'Connecting...';
      });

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
        setState(() {
          _connectionStatus = 'Connected';
        });

        _showMessage('PrimeNet VPN connected.');
      }
    } on SocketException {
      if (mounted) {
        setState(() {
          _connectionStatus = 'Disconnected';
        });

        _showMessage('Turn ON Mobile Data.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _connectionStatus = 'Disconnected';
        });

        _showMessage(
          error.toString().replaceFirst(
            'Exception: ',
            '',
          ),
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

    final prefs =
        await SharedPreferences.getInstance();

    await prefs.setBool(
      'primenet_message_read',
      true,
    );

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
              onPressed: () =>
                  Navigator.pop(dialogContext),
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final circleSize = min(
                190.0,
                constraints.maxWidth * 0.52,
              );

              final topGap = (
                constraints.maxHeight * 0.10
              ).clamp(48.0, 72.0);

              return ListView(
                physics:
                    const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  18,
                  8,
                  18,
                  14,
                ),
                children: [
                  _buildHeader(),

                  SizedBox(height: topGap),

                  _buildConnectionCircle(circleSize),

                  const SizedBox(height: 36),

                  _buildConnectionHint(),

                  const SizedBox(height: 19),

                  _buildServerAndPing(),

                  const SizedBox(height: 10),

                  _buildLiveSpeed(),

                  const SizedBox(height: 22),

                  _buildFooter(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 50,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Center(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'PRIME NET ',
                    style: TextStyle(
                      color: Colors.white,
                    ),
                  ),
                  TextSpan(
                    text: 'VPN',
                    style: TextStyle(
                      color: blue,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
              ),
            ),
          ),

          Positioned(
            right: 0,
            child: SizedBox(
              width: 45,
              height: 45,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: blue.withValues(
                          alpha: 0.25,
                        ),
                      ),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      onPressed: _openNotifications,
                      icon: const Icon(
                        Icons.notifications_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),

                  if (_hasUnreadMessage)
                    const Positioned(
                      right: 2,
                      top: 1,
                      child: CircleAvatar(
                        radius: 6,
                        backgroundColor: Colors.redAccent,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionCircle(double size) {
    final glow = _glowColor;

    return Center(
      child: GestureDetector(
        onTap: _loading
            ? null
            : _onConnectPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment.center,
              radius: 0.85,
              colors: [
                Color(0xFF092D70),
                Color(0xFF061A48),
                Color(0xFF020B25),
              ],
            ),
            border: Border.all(
              color: glow,
              width: 4,
            ),
            boxShadow: [
              BoxShadow(
                color: glow.withValues(alpha: 0.35),
                blurRadius: 38,
                spreadRadius: 5,
              ),
              BoxShadow(
                color: blue.withValues(alpha: 0.20),
                blurRadius: 65,
                spreadRadius: 12,
              ),
            ],
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'P',
                  style: TextStyle(
                    color: blue,
                    fontSize: 53,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                  ),
                ),

                const SizedBox(height: 1),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _connectionStatus,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),

                const SizedBox(height: 7),

                Text(
                  _connectionTime,
                  style: const TextStyle(
                    color: green,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),

                if (_loading) ...[
                  const SizedBox(height: 8),
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: orange,
                      strokeWidth: 2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionHint() {
    return Center(
      child: Text(
        _loading
            ? 'Please wait...'
            : _connected
                ? 'Connected • Tap to disconnect'
                : 'Disconnected • Tap to connect',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: green,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildServerAndPing() {
    return Row(
      children: [
        Expanded(
          child: _infoCard(
            title: 'Server',
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '🇿🇦',
                  style: TextStyle(fontSize: 25),
                ),
                SizedBox(width: 7),
                Flexible(
                  child: Text(
                    'Prime Server',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: _infoCard(
            title: 'PING',
            child: const Text(
              '-- ms',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoCard({
    required String title,
    required Widget child,
  }) {
    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF071E50),
            Color(0xFF06143A),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: blue.withValues(alpha: 0.27),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: muted,
              fontSize: 13,
            ),
          ),

          const SizedBox(height: 6),

          child,
        ],
      ),
    );
  }

  Widget _buildLiveSpeed() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF08265B),
            Color(0xFF06163D),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: blue.withValues(alpha: 0.32),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.12),
            blurRadius: 17,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              9,
            ),
            child: Text(
              'LIVE SPEED',
              style: TextStyle(
                color: muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          Divider(
            height: 1,
            color: blue.withValues(alpha: 0.25),
          ),

          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_downward_rounded,
                    label: 'DOWNLOAD',
                    value: _download,
                    color: cyan,
                  ),
                ),

                VerticalDivider(
                  width: 1,
                  color: blue.withValues(alpha: 0.25),
                ),

                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_upward_rounded,
                    label: 'UPLOAD',
                    value: _upload,
                    color: green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _speedItem({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.20),
                  blurRadius: 15,
                ),
              ],
            ),
            child: Icon(
              icon,
              color: color,
              size: 27,
            ),
          ),

          const SizedBox(width: 7),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 5),

                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return const Center(
      child: Text(
        'CREATED BY - NELISEKA AND R.MUKHETHWA',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          letterSpacing: 0.2,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
