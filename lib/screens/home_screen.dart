
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sing_box/sing_box.dart';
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
  static const Color gold = Color(0xFFD3AB4B);
  static const Color muted = Color(0xFF8FA5C2);
  static const Color green = Color(0xFF00D99A);
  static const Color orange = Color(0xFFFFA52E);

  static const String panelUrl = 'https://primenet-vpn.onrender.com';
  static const String whatsappUrl = 'https://wa.me/27728582891';

  Timer? _refreshTimer;
  Timer? _clockTimer;

  StreamSubscription<dynamic>? _statusSubscription;
  StreamSubscription<dynamic>? _statsSubscription;
  StreamSubscription<dynamic>? _stateSubscription;

  bool _loading = true;
  bool _connecting = false;
  bool _connected = false;
  bool _hasUnreadMessage = false;

  String _deviceId = '';
  String _token = '';

  String _accountName = 'PrimeNet Customer';
  String _statusMessage = 'Checking account...';
  String _serverName = 'Loading server...';
  String _serverAddress = '';
  String _protocol = '';
  String _expiry = 'Not available';
  String _quota = 'Not available';
  String _used = 'Not available';
  String _remaining = 'Not available';
  String _customMessage = '';

  String _download = '0 B/s';
  String _upload = '0 B/s';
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

    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();

    super.dispose();
  }

  void _message(String message) {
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

  Future<void> _initializeHome() async {
    try {
      if (!SingBox.instance.isInitialized) {
        await SingBox.instance.initialize();
      }

      _listenToVpn();

      final prefs = await SharedPreferences.getInstance();

      _deviceId = prefs.getString('primenet_device_id') ?? '';

      if (_deviceId.isEmpty) {
        throw Exception(
          'Device ID is missing. Open Settings and activate your account.',
        );
      }

      _token = prefs.getString('primenet_session_token') ??
          prefs.getString('primenet_token') ??
          '';

      if (_token.isEmpty) {
        final activation =
            prefs.getString('primenet_trial_activation');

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
        throw Exception(
          'No panel session token found. Activate your account in Settings.',
        );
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
            _statusMessage = 'VPN connected';

            _connectionStartedAt ??= DateTime.now();
          } else if (name == 'disconnected') {
            _connecting = false;
            _connected = false;
            _connectionStartedAt = null;
            _connectionTime = '00:00:00';
            _download = '0 B/s';
            _upload = '0 B/s';

            if (_statusMessage == 'VPN connected') {
              _statusMessage = 'VPN disconnected';
            }
          }
        });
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
        if (!mounted) return;

        final dynamic s = stats;

        final download = _number(s.downloadSpeed);
        final upload = _number(s.uploadSpeed);

        setState(() {
          _download = _formatSpeed(download);
          _upload = _formatSpeed(upload);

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

          if (startedAt is DateTime && startedAt != DateTime(1970)) {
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
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatSpeed(double bytes) {
    if (bytes < 1024) {
      return '${bytes.toStringAsFixed(0)} B/s';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB/s';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB/s';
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
    if (!mounted) return;

    if (!_connecting && !_connected) return;

    final started = _connectionStartedAt;

    if (started == null) {
      return;
    }

    final elapsed = DateTime.now().difference(started);

    setState(() {
      _connectionTime = _formatDuration(elapsed);
    });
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

      final quotaBytes = _number(data['quota_bytes']);
      final usedBytes = _number(data['traffic_used_bytes']);

      final remainingBytes = quotaBytes <= 0
          ? 0
          : (quotaBytes - usedBytes).clamp(0, quotaBytes);

      if (!mounted) return;

      setState(() {
        _config = config;
        _account = data;

        _accountName = (data['account_name'] ??
                data['visible_name'] ??
                'PrimeNet Customer')
            .toString();

        _expiry = _formatExpiry(data['expires']);

        _quota = quotaBytes <= 0
            ? 'Unlimited'
            : _formatBytes(quotaBytes);

        _used = _formatBytes(usedBytes);

        _remaining = quotaBytes <= 0
            ? 'Unlimited'
            : _formatBytes(remainingBytes);

        _customMessage =
            (data['custom_message'] ?? '').toString();

        _hasUnreadMessage = _customMessage.isNotEmpty;

        _protocol =
            (config['protocol'] ?? data['protocol'] ?? '')
                .toString()
                .toUpperCase();

        _serverAddress =
            (config['server'] ?? '').toString();

        _serverName = (config['name'] ??
                data['server_name'] ??
                _protocol)
            .toString();

        _statusMessage = canConnect
            ? 'Your account is ready'
            : (data['blocked_reason'] ??
                    'Your account is not allowed to connect.')
                .toString();

        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      if (!silent) {
        setState(() {
          _loading = false;
          _statusMessage = _cleanError(error);
        });
      }
    }
  }

  String _formatExpiry(dynamic value) {
    if (value == null || value.toString().isEmpty) {
      return 'Not available';
    }

    final parsed = DateTime.tryParse(value.toString());

    if (parsed == null) return value.toString();

    final local = parsed.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  String _formatBytes(double bytes) {
    if (bytes <= 0) return '0 B';

    const units = ['B', 'KB', 'MB', 'GB', 'TB'];

    var value = bytes;
    var index = 0;

    while (value >= 1024 && index < units.length - 1) {
      value /= 1024;
      index++;
    }

    return '${value.toStringAsFixed(2)} ${units[index]}';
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

    if (_loading) {
      _message('Please wait while your account loads.');
      return;
    }

    final status =
        (_account['status'] ?? '').toString().toLowerCase();

    final canConnect = _account['can_connect'] == true ||
        status == 'active' ||
        status == 'enabled';

    if (!canConnect) {
      _message(_statusMessage);
      return;
    }

    if (_config.isEmpty) {
      _message('The panel has not provided a server configuration.');
      return;
    }

    setState(() {
      _connecting = true;
      _connected = false;
      _connectionStartedAt = DateTime.now();
      _connectionTime = '00:00:00';
      _download = '0 B/s';
      _upload = '0 B/s';
      _statusMessage = 'Preparing server configuration...';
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

      setState(() {
        _connected = SingBox.instance.isConnected;
        _connecting = false;

        if (_connected) {
          _statusMessage = 'VPN connected';
          _connectionStartedAt ??= DateTime.now();
        } else {
          _statusMessage = 'Connection was not confirmed';
        }
      });

      if (!_connected) {
        _message('The VPN did not confirm a connection.');
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _connecting = false;
        _connected = false;
        _connectionStartedAt = null;
        _connectionTime = '00:00:00';
        _download = '0 B/s';
        _upload = '0 B/s';
        _statusMessage = _cleanError(error);
      });

      _message(_cleanError(error));
    }
  }

  Future<void> _disconnect() async {
    try {
      await SingBox.instance.disconnect();

      if (!mounted) return;

      setState(() {
        _connected = false;
        _connecting = false;
        _connectionStartedAt = null;
        _connectionTime = '00:00:00';
        _download = '0 B/s';
        _upload = '0 B/s';
        _statusMessage = 'VPN disconnected';
      });
    } catch (error) {
      _message(_cleanError(error));
    }
  }

  Future<void> _openNotifications() async {
    await _refreshSession(silent: true);

    if (!mounted) return;

    final message = _customMessage.isEmpty
        ? 'You have no new messages.'
        : _customMessage;

    setState(() {
      _hasUnreadMessage = false;
    });

    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('primenet_message_read', true);

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text(
          'PrimeNet messages',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          message,
          style: const TextStyle(
            color: muted,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'CLOSE',
              style: TextStyle(color: cyan),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _contactSeller() async {
    try {
      final opened = await launchUrl(
        Uri.parse(whatsappUrl),
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        _message('Could not open WhatsApp.');
      }
    } catch (_) {
      _message('Could not open WhatsApp.');
    }
  }

  Widget _serverCard() {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: blue.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SERVER',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.public_rounded,
                  color: cyan,
                  size: 25,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    _serverName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              _protocol.isEmpty ? 'No protocol' : _protocol,
              style: const TextStyle(
                color: muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pingCard() {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: blue.withValues(alpha: 0.25),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PING',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _ping,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Latency',
              style: TextStyle(
                color: muted,
                fontSize: 11,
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
            padding: EdgeInsets.fromLTRB(17, 15, 17, 13),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'LIVE SPEED',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            color: blue.withValues(alpha: 0.2),
          ),
          Row(
            children: [
              Expanded(
                child: _speedItem(
                  icon: Icons.arrow_downward_rounded,
                  label: 'DOWNLOAD',
                  value: _download,
                  color: cyan,
                ),
              ),
              Container(
                width: 1,
                height: 78,
                color: blue.withValues(alpha: 0.2),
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
        horizontal: 12,
        vertical: 17,
      ),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 9,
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
                      fontSize: 15,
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

  Widget _accountPanel() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: blue.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        children: [
          _accountLine('CUSTOMER', _accountName),
          _accountLine('EXPIRY', _expiry),
          _accountLine('TRAFFIC LIMIT', _quota),
          _accountLine('TRAFFIC USED', _used),
          _accountLine('TRAFFIC REMAINING', _remaining),
        ],
      ),
    );
  }

  Widget _accountLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: muted,
                fontSize: 10,
                letterSpacing: 0.7,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _connectionButton() {
    final Color ringColor = _connected
        ? green
        : _connecting
            ? orange
            : blue;

    return GestureDetector(
      onTap: _connecting ? null : _connect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        width: 190,
        height: 190,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF071B42),
          border: Border.all(
            color: ringColor,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: ringColor.withValues(alpha: 0.18),
              blurRadius: 35,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'P',
              style: TextStyle(
                color: blue,
                fontSize: 85,
                height: 1,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _connectionTime,
              style: const TextStyle(
                color: green,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            if (_connecting) ...[
              const SizedBox(height: 7),
              const SizedBox(
                width: 18,
                height: 18,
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

    return Column(
      children: [
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          _statusMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            height: 1.4,
          ),
        ),
      ],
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
          onRefresh: () => _refreshSession(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 28),
            children: [
              Row(
                children: [
                  const Spacer(),
                  const Text(
                    'PRIME NET ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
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
                    child: IconButton(
                      onPressed: _openNotifications,
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(
                            Icons.notifications_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                          if (_hasUnreadMessage)
                            Positioned(
                              right: -2,
                              top: -2,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: gold,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 48),

              Center(
                child: _connectionButton(),
              ),

              const SizedBox(height: 23),

              _connectionStatus(),

              const SizedBox(height: 32),

              Row(
                children: [
                  _serverCard(),
                  const SizedBox(width: 12),
                  _pingCard(),
                ],
              ),

              const SizedBox(height: 17),

              _speedPanel(),

              const SizedBox(height: 22),

              _accountPanel(),

              const SizedBox(height: 18),

              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _contactSeller,
                  icon: const Icon(
                    Icons.support_agent_rounded,
                    size: 20,
                  ),
                  label: const Text(
                    'CONTACT SELLER',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: gold,
                    side: BorderSide(
                      color: gold.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              const Center(
                child: Text(
                  'CREATED BY - NELISEKA AND R.MUKHETHWA',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: muted,
                    fontSize: 9,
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
}
