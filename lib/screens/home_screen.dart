
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sing_box/sing_box.dart';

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
  static const Color green = Color(0xFF00D99A);
  static const Color orange = Color(0xFFFFA52E);

  static const String panelUrl = 'https://primenet-vpn.onrender.com';

  Timer? _refreshTimer;
  Timer? _clockTimer;
  Timer? _pingTimer;

  StreamSubscription<dynamic>? _statusSubscription;
  StreamSubscription<dynamic>? _statsSubscription;
  StreamSubscription<dynamic>? _stateSubscription;

  bool _loading = true;
  bool _connecting = false;
  bool _connected = false;
  bool _pingRunning = false;

  String _deviceId = '';
  String _token = '';

  String _statusMessage = 'Checking account...';
  String _download = '0 KB/s';
  String _upload = '0 KB/s';
  String _connectionTime = '00:00:00';
  String _ping = '-- ms';

  Map<String, dynamic> _account = {};
  Map<String, dynamic> _config = {};

  DateTime? _connectionStartedAt;

  @override
  void initState() {
    super.initState();

    _initializeHome();

    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateConnectionClock(),
    );

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshSession(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _clockTimer?.cancel();
    _pingTimer?.cancel();

    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();

    super.dispose();
  }

  Future<void> _initializeHome() async {
    try {
      if (!SingBox.instance.isInitialized) {
        await SingBox.instance.initialize();
      }

      _listenToVpn();

      final prefs = await SharedPreferences.getInstance();

      _deviceId = prefs.getString('primenet_device_id') ?? '';

      if (_deviceId.isEmpty) {
        throw Exception('Device ID is missing. Activate your account in Settings.');
      }

      _token = prefs.getString('primenet_session_token') ??
          prefs.getString('primenet_token') ??
          '';

      if (_token.isEmpty) {
        final activation = prefs.getString('primenet_trial_activation');

        if (activation != null && activation.isNotEmpty) {
          try {
            final decoded = jsonDecode(activation);
            if (decoded is Map) {
              _token = _findToken(decoded);
            }
          } catch (_) {}
        }
      }

      if (_token.isEmpty) {
        throw Exception('No panel session token found. Activate your account in Settings.');
      }

      await _refreshSession();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _statusMessage = _cleanError(error);
      });
    }
  }

  void _listenToVpn() {
    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();

    _statusSubscription =
        SingBox.instance.watchConnectionStatus().listen(
      (status) {
        if (!mounted) return;

        final name = status.toString().split('.').last.toLowerCase();

        setState(() {
          _connecting = name == 'connecting' ||
              name == 'disconnecting';

          _connected = name == 'connected';

          if (_connected) {
            _connecting = false;
            _connectionStartedAt ??= DateTime.now();
            _statusMessage = 'VPN connected';
          } else if (name == 'disconnected') {
            _connecting = false;
            _connected = false;
            _connectionStartedAt = null;
            _connectionTime = '00:00:00';
            _download = '0 KB/s';
            _upload = '0 KB/s';
            _ping = '-- ms';
            _pingRunning = false;
            _pingTimer?.cancel();
            _statusMessage = 'VPN disconnected';
          }
        });

        if (_connected) {
          _schedulePing();
        }
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _statusMessage = _cleanError(error);
        });
      },
    );

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen(
      (stats) {
        if (!mounted || !_connected) return;

        final dynamic s = stats;

        setState(() {
          _download = _formatSpeed(_number(s.downloadSpeed));
          _upload = _formatSpeed(_number(s.uploadSpeed));

          final duration = s.duration;
          if (duration is Duration) {
            _connectionTime = _formatDuration(duration);
          }
        });
      },
      onError: (_) {},
    );

    _stateSubscription =
        SingBox.instance.watchConnectionState().listen(
      (state) {
        if (!mounted) return;

        final dynamic s = state;

        try {
          final startedAt = s.startedAt;
          if (startedAt is DateTime &&
              startedAt != DateTime(1970)) {
            _connectionStartedAt = startedAt;
          }
        } catch (_) {}

        try {
          final error = s.error;
          if (error != null && error.toString().isNotEmpty) {
            setState(() {
              _statusMessage = error.toString();
            });
          }
        } catch (_) {}
      },
      onError: (_) {},
    );
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  String _formatSpeed(double bytes) {
    if (bytes < 1024) {
      return '${bytes.toStringAsFixed(0)} B/s';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB/s';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB/s';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes =
        (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds =
        (duration.inSeconds % 60).toString().padLeft(2, '0');

    return '$hours:$minutes:$seconds';
  }

  void _updateConnectionClock() {
    if (!mounted || (!_connecting && !_connected)) return;

    final started = _connectionStartedAt;
    if (started == null) return;

    setState(() {
      _connectionTime = _formatDuration(
        DateTime.now().difference(started),
      );
    });
  }

  void _schedulePing() {
    if (_pingRunning || !_connected) return;

    _pingTimer?.cancel();
    _pingRunning = true;

    setState(() {
      _ping = '-- ms';
    });

    _pingTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _connected) {
        _measurePing();
      }
    });
  }

  Future<void> _measurePing() async {
    if (!_connected || !mounted) return;

    final server = (_config['server'] ?? '').toString().trim();
    final port = int.tryParse('${_config['port']}') ?? 0;

    if (server.isEmpty || port < 1 || port > 65535) {
      if (mounted) {
        setState(() {
          _ping = '-- ms';
          _pingRunning = false;
        });
      }
      return;
    }

    Socket? socket;
    final stopwatch = Stopwatch()..start();

    try {
      socket = await Socket.connect(
        server,
        port,
        timeout: const Duration(seconds: 5),
      );

      stopwatch.stop();

      if (!mounted || !_connected) return;

      setState(() {
        _ping = '${stopwatch.elapsedMilliseconds} ms';
        _pingRunning = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _ping = '-- ms';
        _pingRunning = false;
      });
    } finally {
      socket?.destroy();
    }
  }

  String _findToken(Map<dynamic, dynamic> data) {
    final direct = data['token'] ??
        data['access_token'] ??
        data['session_token'];

    if (direct != null && direct.toString().isNotEmpty) {
      return direct.toString();
    }

    for (final key in ['data', 'session', 'result']) {
      final nested = data[key];
      if (nested is Map) {
        final found = _findToken(nested);
        if (found.isNotEmpty) return found;
      }
    }

    return '';
  }

  String _cleanError(Object error) {
    return error
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('SocketException: ', '');
  }

  Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final uri = Uri.parse('$panelUrl$path');

      final request = method == 'POST'
          ? await client.postUrl(uri).timeout(
                const Duration(seconds: 25),
              )
          : await client.getUrl(uri).timeout(
                const Duration(seconds: 25),
              );

      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );
      request.headers.set('X-Device-Id', _deviceId);
      request.headers.set(
        'X-Device-Name',
        Platform.isAndroid ? 'Android device' : 'Mobile device',
      );
      request.headers.set(
        'X-Device-Platform',
        Platform.operatingSystem,
      );
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $_token',
      );

      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(
            const Duration(seconds: 25),
          );

      final responseBody = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      Map<String, dynamic> data = {};

      try {
        final decoded = jsonDecode(responseBody);
        if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        throw Exception('The panel returned an invalid response.');
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'Panel request failed (${response.statusCode}).')
              .toString(),
        );
      }

      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _refreshSession({bool silent = false}) async {
    if (_deviceId.isEmpty || _token.isEmpty) return;

    try {
      final data = await _request('/api/client/session');

      final rawConfig = data['config'];

      if (rawConfig is! Map) {
        throw Exception(
          'The panel did not return a valid VPN configuration.',
        );
      }

      final config = Map<String, dynamic>.from(rawConfig);
      final status = (data['status'] ?? '').toString().toLowerCase();

      final canConnect = data['can_connect'] == true ||
          status == 'active' ||
          status == 'enabled';

      if (!mounted) return;

      setState(() {
        _config = config;
        _account = data;
        _loading = false;

        _statusMessage = canConnect
            ? 'Your account is ready'
            : (data['blocked_reason'] ??
                    'Your account is not allowed to connect.')
                .toString();
      });
    } catch (error) {
      if (!mounted || silent) return;

      setState(() {
        _loading = false;
        _statusMessage = _cleanError(error);
      });
    }
  }

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> config,
  ) {
    final protocol =
        (config['protocol'] ?? '').toString().toUpperCase();

    final server = (config['server'] ?? '').toString().trim();
    final port = int.tryParse('${config['port']}') ?? 0;
    final secret = (config['secret'] ?? '').toString().trim();

    if (server.isEmpty || port < 1 || port > 65535) {
      throw Exception('The panel server address or port is invalid.');
    }

    if (secret.isEmpty) {
      throw Exception('The panel server credentials are missing.');
    }

    final outbound = <String, dynamic>{
      'tag': 'primenet',
      'server': server,
      'server_port': port,
    };

    if (protocol == 'VLESS') {
      outbound['type'] = 'vless';
      outbound['uuid'] = secret;

      final flow = (config['flow'] ?? '').toString();
      if (flow.isNotEmpty) {
        outbound['flow'] = flow;
      }
    } else if (protocol == 'TROJAN') {
      outbound['type'] = 'trojan';
      outbound['password'] = secret;
    } else if (protocol == 'VMESS') {
      outbound['type'] = 'vmess';
      outbound['uuid'] = secret;
      outbound['security'] =
          (config['method'] ?? 'auto').toString();
      outbound['alter_id'] = 0;
    } else if (protocol == 'SHADOWSOCKS') {
      outbound['type'] = 'shadowsocks';
      outbound['method'] =
          (config['method'] ?? 'aes-128-gcm').toString();
      outbound['password'] = secret;
    } else {
      throw Exception('Unsupported protocol: $protocol');
    }

    final security =
        (config['security'] ?? 'none').toString().toLowerCase();

    if (security == 'tls' || security == 'reality') {
      final sni = (config['sni'] ?? '').toString().trim();

      if (sni.isEmpty) {
        throw Exception('The TLS server name is missing.');
      }

      final tls = <String, dynamic>{
        'enabled': true,
        'server_name': sni,
      };

      final alpn = (config['alpn'] ?? '').toString();
      if (alpn.isNotEmpty) {
        tls['alpn'] =
            alpn.split(',').map((item) => item.trim()).toList();
      }

      final fingerprint =
          (config['fingerprint'] ?? '').toString();

      if (fingerprint.isNotEmpty) {
        tls['utls'] = {
          'enabled': true,
          'fingerprint': fingerprint,
        };
      }

      if (security == 'reality') {
        final publicKey =
            (config['public_key'] ?? '').toString();

        if (publicKey.isEmpty) {
          throw Exception('The Reality public key is missing.');
        }

        tls['reality'] = {
          'enabled': true,
          'public_key': publicKey,
          'short_id': (config['short_id'] ?? '').toString(),
        };
      }

      outbound['tls'] = tls;
    }

    final transport =
        (config['transport'] ?? 'tcp').toString().toLowerCase();

    if (transport == 'ws') {
      outbound['transport'] = {
        'type': 'ws',
        'path': (config['path'] ?? '/').toString(),
        if ((config['host'] ?? '').toString().isNotEmpty)
          'headers': {
            'Host': (config['host'] ?? '').toString(),
          },
      };
    } else if (transport == 'grpc') {
      final serviceName =
          (config['service_name'] ?? '').toString();

      if (serviceName.isEmpty) {
        throw Exception('The gRPC service name is missing.');
      }

      outbound['transport'] = {
        'type': 'grpc',
        'service_name': serviceName,
      };
    } else if (transport == 'httpupgrade') {
      outbound['transport'] = {
        'type': 'httpupgrade',
        'path': (config['path'] ?? '/').toString(),
        if ((config['host'] ?? '').toString().isNotEmpty)
          'host': (config['host'] ?? '').toString(),
      };
    } else if (transport == 'xhttp') {
      throw Exception(
        'XHTTP needs a compatible sing-box core configuration.',
      );
    } else if (transport != 'tcp' && transport.isNotEmpty) {
      throw Exception('Unsupported transport: $transport');
    }

    if (config['mux'] == true &&
        protocol != 'SHADOWSOCKS') {
      outbound['multiplex'] = {
        'enabled': true,
      };
    }

    if (config['proxy'] == true) {
      throw Exception(
        'This panel configuration has a proxy enabled, but it does not '
        'include the proxy host and payload required by the app.',
      );
    }

    return outbound;
  }

  Future<void> _connect() async {
    if (_connecting) return;

    if (_connected) {
      await _disconnect();
      return;
    }

    if (_loading) return;

    final status =
        (_account['status'] ?? '').toString().toLowerCase();

    final canConnect = _account['can_connect'] == true ||
        status == 'active' ||
        status == 'enabled';

    if (!canConnect || _config.isEmpty) return;

    setState(() {
      _connecting = true;
      _connected = false;
      _connectionStartedAt = DateTime.now();
      _connectionTime = '00:00:00';
      _download = '0 KB/s';
      _upload = '0 KB/s';
      _ping = '-- ms';
      _statusMessage = 'Connecting...';
    });

    try {
      final outbound = _buildOutbound(_config);

      final configuration = jsonEncode({
        'log': {
          'level': 'warn',
          'timestamp': true,
        },
        'dns': {
          'servers': [
            {
              'tag': 'remote-dns',
              'address': '1.1.1.1',
              'detour': 'primenet',
            },
            {
              'tag': 'local-dns',
              'address': 'local',
            },
          ],
          'final': 'remote-dns',
        },
        'inbounds': [
          {
            'type': 'tun',
            'tag': 'tun-in',
            'interface_name': 'tun0',
            'address': [
              '172.19.0.1/30',
              'fdfe:dcba:9876::1/126',
            ],
            'auto_route': true,
            'strict_route': true,
            'stack': 'mixed',
          },
        ],
        'outbounds': [
          outbound,
          {
            'type': 'direct',
            'tag': 'direct',
          },
          {
            'type': 'block',
            'tag': 'block',
          },
        ],
        'route': {
          'auto_detect_interface': true,
          'final': 'primenet',
        },
      });

      final validationError =
          await SingBox.instance.validateConfig(configuration);

      if (validationError != null &&
          validationError.isNotEmpty) {
        throw Exception(validationError);
      }

      await SingBox.instance.connect(
        configuration,
        timeout: const Duration(seconds: 45),
      );

      if (!mounted) return;

      final isNowConnected = SingBox.instance.isConnected;

      setState(() {
        _connected = isNowConnected;
        _connecting = false;

        if (_connected) {
          _statusMessage = 'VPN connected';
          _connectionStartedAt ??= DateTime.now();
        } else {
          _statusMessage = 'Connection was not confirmed';
          _connectionStartedAt = null;
          _connectionTime = '00:00:00';
        }
      });

      if (_connected) {
        _schedulePing();
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _connecting = false;
        _connected = false;
        _connectionStartedAt = null;
        _connectionTime = '00:00:00';
        _download = '0 KB/s';
        _upload = '0 KB/s';
        _ping = '-- ms';
        _statusMessage = _cleanError(error);
      });
    }
  }

  Future<void> _disconnect() async {
    _pingTimer?.cancel();

    try {
      await SingBox.instance.disconnect();

      if (!mounted) return;

      setState(() {
        _connected = false;
        _connecting = false;
        _connectionStartedAt = null;
        _connectionTime = '00:00:00';
        _download = '0 KB/s';
        _upload = '0 KB/s';
        _ping = '-- ms';
        _pingRunning = false;
        _statusMessage = 'VPN disconnected';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = _cleanError(error);
      });
    }
  }

  Widget _connectionButton(double size) {
    final Color ringColor = _connected
        ? green
        : _connecting
            ? orange
            : blue;

    return GestureDetector(
      onTap: _connecting ? null : _connect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF071B42),
          border: Border.all(
            color: ringColor,
            width: 4,
          ),
          boxShadow: [
            BoxShadow(
              color: ringColor.withValues(alpha: 0.20),
              blurRadius: 35,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'P',
              style: TextStyle(
                color: blue,
                fontSize: size * 0.49,
                height: 1,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _connectionTime,
                style: const TextStyle(
                  color: green,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            if (_connecting) ...[
              const SizedBox(height: 7),
              const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: orange,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _connectionStatus() {
    final color = _connected
        ? green
        : _connecting
            ? orange
            : blue;

    final text = _connected
        ? 'CONNECTED'
        : _connecting
            ? 'CONNECTING...'
            : 'DISCONNECTED';

    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: color,
        fontSize: 16,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _serverCard() {
    return Expanded(
      child: Container(
        height: 90,
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: blue.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Server',
              style: TextStyle(
                color: muted,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Text('🇿🇦', style: TextStyle(fontSize: 25)),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Prime Server',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pingCard() {
    return Expanded(
      child: Container(
        height: 90,
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: blue.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'PING',
              style: TextStyle(
                color: muted,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _ping,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _speedPanel() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1E43),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: blue.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(17, 13, 17, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'LIVE SPEED',
                style: TextStyle(
                  color: muted,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            color: blue.withValues(alpha: 0.2),
          ),
          SizedBox(
            height: 88,
            child: Row(
              children: [
                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_downward_rounded,
                    label: 'DOWNLOAD',
                    value: _connected ? _download : '0 KB/s',
                    color: cyan,
                  ),
                ),
                Container(
                  width: 1,
                  height: 88,
                  color: blue.withValues(alpha: 0.2),
                ),
                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_upward_rounded,
                    label: 'UPLOAD',
                    value: _connected ? _upload : '0 KB/s',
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
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: color,
              size: 25,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 10,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableHeight = constraints.maxHeight;

            final circleSize =
                (availableHeight * 0.29).clamp(150.0, 205.0);

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SizedBox(
                    height: 50,
                    child: Row(
                      children: [
                        const Spacer(),
                        const Text(
                          'PRIME NET ',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const Text(
                          'VPN',
                          style: TextStyle(
                            color: blue,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: blue.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(
                              Icons.notifications_rounded,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Center(
                    child: _connectionButton(circleSize),
                  ),

                  _connectionStatus(),

                  Row(
                    children: [
                      _serverCard(),
                      const SizedBox(width: 12),
                      _pingCard(),
                    ],
                  ),

                  _speedPanel(),

                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Text(
                      'CREATED BY - NELISEKA AND R.MUKHETHWA',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
