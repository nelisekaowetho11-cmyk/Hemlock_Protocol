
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
  StreamSubscription<SingBoxConnectionStats>? _statsSubscription;

  bool _loading = true;
  bool _connecting = false;
  bool _connected = false;
  bool _hasUnreadMessage = false;

  DateTime? _connectionStartedAt;
  Duration _connectionDuration = Duration.zero;

  String _deviceId = '';
  String _token = '';

  String _accountName = 'PrimeNet Customer';
  String _statusMessage = 'Checking account...';
  String _serverName = 'No server selected';
  String _serverAddress = '';
  String _protocol = '';
  String _expiry = 'Not available';
  String _quota = 'Not available';
  String _used = 'Not available';
  String _remaining = 'Not available';
  String _customMessage = '';

  String _download = '0 B/s';
  String _upload = '0 B/s';
  String _ping = '-- ms';

  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _serverConfig = {};
  List<dynamic> _servers = [];

  @override
  void initState() {
    super.initState();

    _initializeHome();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshSession(silent: true),
    );

    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateClock(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _clockTimer?.cancel();
    _statsSubscription?.cancel();
    super.dispose();
  }

  void _updateClock() {
    if (!mounted || (!_connecting && !_connected)) return;

    if (_connectionStartedAt != null) {
      setState(() {
        _connectionDuration =
            DateTime.now().difference(_connectionStartedAt!);
      });
    }
  }

  String get _timerText {
    final hours = _connectionDuration.inHours
        .toString()
        .padLeft(2, '0');
    final minutes = (_connectionDuration.inMinutes % 60)
        .toString()
        .padLeft(2, '0');
    final seconds = (_connectionDuration.inSeconds % 60)
        .toString()
        .padLeft(2, '0');

    return '$hours:$minutes:$seconds';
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

  String _cleanError(Object error) {
    return error
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('SocketException: ', '');
  }

  Future<void> _initializeHome() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      _deviceId =
          prefs.getString('primenet_device_id') ?? '';

      if (_deviceId.isEmpty) {
        throw Exception(
          'Device ID is missing. Open Settings first.',
        );
      }

      _token =
          prefs.getString('primenet_session_token') ??
          prefs.getString('primenet_token') ??
          '';

      if (_token.isEmpty) {
        final saved =
            prefs.getString('primenet_trial_activation');

        if (saved != null && saved.isNotEmpty) {
          try {
            final decoded = jsonDecode(saved);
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
          ? await client.postUrl(uri)
          : await client.getUrl(uri);

      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );

      request.headers.set('X-Device-Id', _deviceId);
      request.headers.set(
        'X-Device-Name',
        'Android device',
      );
      request.headers.set(
        'X-Device-Platform',
        Platform.operatingSystem,
      );

      if (_token.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_token',
        );
      }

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

      Map<String, dynamic> data;

      try {
        final decoded = jsonDecode(responseBody);

        if (decoded is! Map) {
          throw Exception();
        }

        data = Map<String, dynamic>.from(decoded);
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

      // Supports both the flat panel response and the older
      // profile + servers response.
      final rawProfile = data['profile'];

      final profile = rawProfile is Map
          ? Map<String, dynamic>.from(rawProfile)
          : <String, dynamic>{};

      final rawConfig = data['config'];
      final config = rawConfig is Map
          ? Map<String, dynamic>.from(rawConfig)
          : <String, dynamic>{};

      final rawServers = data['servers'];
      final servers = rawServers is List
          ? rawServers
          : <dynamic>[];

      if (profile.isEmpty) {
        profile['name'] =
            data['account_name'] ?? 'PrimeNet Customer';

        profile['status'] = data['status'];
        profile['expires'] = data['expires'];
        profile['can_connect'] =
            data['can_connect'] ??
            data['status']?.toString().toLowerCase() == 'active';

        profile['custom_message'] =
            data['custom_message'];

        profile['quota_bytes'] = data['quota_bytes'];
        profile['traffic_used_bytes'] =
            data['traffic_used_bytes'];
      }

      if (config.isEmpty && servers.isEmpty) {
        throw Exception(
          'The panel did not return a VPN configuration.',
        );
      }

      if (!mounted) return;

      final canConnect =
          profile['can_connect'] == true ||
          data['can_connect'] == true;

      final quotaBytes =
          _number(data['quota_bytes'] ?? profile['quota_bytes']);

      final usedBytes = _number(
        data['traffic_used_bytes'] ??
            profile['traffic_used_bytes'],
      );

      final unlimited =
          data['unlimited'] == true ||
          profile['unlimited'] == true ||
          quotaBytes <= 0;

      final remainingBytes = unlimited
          ? 0
          : (quotaBytes - usedBytes).clamp(0, quotaBytes);

      Map<String, dynamic> selectedServer = {};

      if (servers.isNotEmpty && servers.first is Map) {
        selectedServer =
            Map<String, dynamic>.from(servers.first as Map);
      }

      if (config.isNotEmpty) {
        selectedServer = config;
      }

      final customMessage =
          (data['custom_message'] ??
                  profile['custom_message'] ??
                  '')
              .toString();

      final prefs = await SharedPreferences.getInstance();
      final messageRead =
          prefs.getBool('primenet_message_read') ?? false;

      setState(() {
        _profile = profile;
        _serverConfig = selectedServer;
        _servers = servers;

        _accountName = (
          profile['name'] ??
          profile['username'] ??
          data['account_name'] ??
          'PrimeNet Customer'
        ).toString();

        _expiry = (
          data['expires'] ??
          profile['expires'] ??
          'Not available'
        ).toString();

        _quota = unlimited
            ? 'Unlimited'
            : _formatBytes(quotaBytes);

        _used = _formatBytes(usedBytes);

        _remaining = unlimited
            ? 'Unlimited'
            : _formatBytes(remainingBytes.toDouble());

        _customMessage = customMessage;
        _hasUnreadMessage =
            customMessage.isNotEmpty && !messageRead;

        _serverName = (
          selectedServer['name'] ??
          selectedServer['tag'] ??
          selectedServer['server'] ??
          'PrimeNet Server'
        ).toString();

        _serverAddress =
            (selectedServer['server'] ??
                    selectedServer['address'] ??
                    '')
                .toString();

        _protocol = (
          selectedServer['protocol'] ??
          data['protocol'] ??
          ''
        ).toString().toUpperCase();

        _statusMessage = canConnect
            ? 'Your account is ready'
            : (
                data['blocked_reason'] ??
                profile['note'] ??
                'Your account is not allowed to connect.'
              ).toString();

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

  double _number(dynamic value) {
    if (value == null) return 0;
    return double.tryParse(value.toString()) ?? 0;
  }

  String _formatBytes(double value) {
    if (value < 0) value = 0;

    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var amount = value;
    var index = 0;

    while (amount >= 1024 && index < units.length - 1) {
      amount /= 1024;
      index++;
    }

    return '${amount.toStringAsFixed(2)} ${units[index]}';
  }

  String _formatSpeed(int bytes) {
    if (bytes <= 0) return '0 B/s';

    if (bytes < 1024) return '$bytes B/s';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB/s';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB/s';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
  }

  String _decodeBase64(String value) {
    var input = value.trim()
        .replaceAll('-', '+')
        .replaceAll('_', '/');

    while (input.length % 4 != 0) {
      input += '=';
    }

    return utf8.decode(base64.decode(input));
  }

  Map<String, dynamic> _decodeVmess(String link) {
    final encoded = link.substring('vmess://'.length);
    final decoded = jsonDecode(_decodeBase64(encoded));

    if (decoded is! Map) {
      throw Exception('Invalid VMess configuration.');
    }

    final data = Map<String, dynamic>.from(decoded);

    return {
      'protocol': 'VMESS',
      'server': data['add'] ?? '',
      'port': int.tryParse('${data['port']}') ?? 443,
      'secret': data['id'] ?? '',
      'method': data['scy'] ?? 'auto',
      'transport': data['net'] ?? 'tcp',
      'security': data['tls'] == 'tls' ? 'tls' : 'none',
      'sni': data['sni'] ?? data['host'] ?? '',
      'path': data['path'] ?? '/',
      'host': data['host'] ?? '',
      'flow': '',
      'public_key': '',
      'short_id': '',
      'fingerprint': '',
      'alpn': '',
      'service_name': '',
      'mux': false,
      'proxy': false,
    };
  }

  Map<String, dynamic> _decodeLink(String link) {
    final value = link.trim();

    if (value.startsWith('vmess://')) {
      return _decodeVmess(value);
    }

    if (value.startsWith('vless://') ||
        value.startsWith('trojan://')) {
      final uri = Uri.parse(value);
      final query = uri.queryParameters;

      return {
        'protocol': value.startsWith('vless://')
            ? 'VLESS'
            : 'TROJAN',
        'server': uri.host,
        'port': uri.port,
        'secret': Uri.decodeComponent(uri.userInfo),
        'transport': query['type'] ?? 'tcp',
        'security': query['security'] ?? 'none',
        'sni': query['sni'] ?? query['serverName'] ?? '',
        'path': query['path'] ?? '/',
        'host': query['host'] ?? '',
        'flow': query['flow'] ?? '',
        'public_key': query['pbk'] ?? '',
        'short_id': query['sid'] ?? '',
        'fingerprint': query['fp'] ?? '',
        'alpn': query['alpn'] ?? '',
        'service_name': query['serviceName'] ?? '',
        'method': '',
        'mux': false,
        'proxy': false,
      };
    }

    if (value.startsWith('ss://')) {
      return _decodeShadowsocks(value);
    }

    throw Exception('Unsupported server configuration.');
  }

  Map<String, dynamic> _decodeShadowsocks(String link) {
    final uri = Uri.parse(link);
    var userInfo = uri.userInfo;

    if (userInfo.isEmpty) {
      final raw = link.substring(5)
          .split('#')
          .first
          .split('?')
          .first;

      final decoded = _decodeBase64(raw);
      final at = decoded.lastIndexOf('@');

      if (at < 0) {
        throw Exception('Invalid Shadowsocks configuration.');
      }

      userInfo = decoded.substring(0, at);
      final address = decoded.substring(at + 1);
      final addressUri = Uri.parse('ss://$address');
      final credentials = userInfo.split(':');

      if (credentials.length < 2) {
        throw Exception('Invalid Shadowsocks credentials.');
      }

      return {
        'protocol': 'SHADOWSOCKS',
        'server': addressUri.host,
        'port': addressUri.port,
        'method': credentials.first,
        'secret': credentials.sublist(1).join(':'),
        'transport': 'tcp',
        'security': 'none',
        'mux': false,
        'proxy': false,
      };
    }

    final credentials = _decodeBase64(userInfo).split(':');

    if (credentials.length < 2) {
      throw Exception('Invalid Shadowsocks credentials.');
    }

    return {
      'protocol': 'SHADOWSOCKS',
      'server': uri.host,
      'port': uri.port,
      'method': credentials.first,
      'secret': credentials.sublist(1).join(':'),
      'transport': 'tcp',
      'security': 'none',
      'mux': false,
      'proxy': false,
    };
  }

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> config,
  ) {
    final protocol =
        (config['protocol'] ?? '').toString().toUpperCase();

    final server = (
      config['server'] ??
      config['address'] ??
      ''
    ).toString();

    final port = int.tryParse('${config['port']}') ?? 0;

    final secret = (
      config['secret'] ??
      config['uuid'] ??
      config['password'] ??
      ''
    ).toString();

    if (server.isEmpty || port <= 0 || port > 65535) {
      throw Exception('The server address or port is invalid.');
    }

    if (secret.isEmpty) {
      throw Exception('The server credentials are missing.');
    }

    if (config['proxy'] == true) {
      throw Exception(
        'This configuration requires proxy details that were not provided.',
      );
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
      if (flow.isNotEmpty) outbound['flow'] = flow;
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
      final sni = (config['sni'] ?? '').toString();

      if (sni.isEmpty) {
        throw Exception('The TLS server name is missing.');
      }

      final tls = <String, dynamic>{
        'enabled': true,
        'server_name': sni,
      };

      final alpn = (config['alpn'] ?? '').toString();

      if (alpn.isNotEmpty) {
        tls['alpn'] = alpn
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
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
          throw Exception('Reality public key is missing.');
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
            'Host': config['host'].toString(),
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
          'host': config['host'].toString(),
      };
    } else if (transport == 'xhttp') {
      throw Exception(
        'XHTTP is not supported by this app configuration.',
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

    return outbound;
  }

  Future<void> _startStats() async {
    await _statsSubscription?.cancel();

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen(
      (stats) {
        if (!mounted) return;

        setState(() {
          _download = _formatSpeed(stats.downloadSpeed);
          _upload = _formatSpeed(stats.uploadSpeed);

          if (stats.duration > Duration.zero) {
            _connectionDuration = stats.duration;
          }
        });
      },
      onError: (_) {},
    );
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

    final canConnect =
        _profile['can_connect'] == true;

    if (!canConnect) {
      _message(_statusMessage);
      return;
    }

    if (_serverConfig.isEmpty) {
      _message('Your panel account has no available server.');
      return;
    }

    setState(() {
      _connecting = true;
      _connectionStartedAt = DateTime.now();
      _connectionDuration = Duration.zero;
      _download = '0 B/s';
      _upload = '0 B/s';
      _ping = '-- ms';
      _statusMessage = 'Preparing server configuration...';
    });

    try {
      Map<String, dynamic> parsed;

      final link = (
        _serverConfig['link'] ??
        _serverConfig['config_link'] ??
        ''
      ).toString();

      if (link.isNotEmpty) {
        parsed = _decodeLink(link);
      } else {
        // The fixed panel endpoint returns the normalized
        // configuration as a JSON object.
        parsed = Map<String, dynamic>.from(_serverConfig);
      }

      final outbound = _buildOutbound(parsed);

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

      await SingBox.instance.checkConfig(configuration);

      await SingBox.instance.connect(
        configuration,
        timeout: const Duration(seconds: 45),
      );

      if (!mounted) return;

      await _startStats();

      setState(() {
        _connected = SingBox.instance.isConnected;
        _connecting = false;
        _statusMessage = _connected
            ? 'VPN connected'
            : 'Connection was not confirmed';
      });

      if (!_connected) {
        _resetConnection();
        _message('The VPN did not confirm a connection.');
        return;
      }

      _testPing();
    } catch (error) {
      if (!mounted) return;

      _resetConnection();

      setState(() {
        _connecting = false;
        _connected = false;
        _statusMessage = _cleanError(error);
      });

      _message(_cleanError(error));
    }
  }

  Future<void> _testPing() async {
    try {
      final result =
          await SingBox.instance.pingOutbound('primenet');

      if (!mounted) return;

      setState(() {
        _ping = '${result.latency.inMilliseconds} ms';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _ping = '-- ms');
    }
  }

  void _resetConnection() {
    _connectionStartedAt = null;
    _connectionDuration = Duration.zero;
    _download = '0 B/s';
    _upload = '0 B/s';
    _ping = '-- ms';
    _statsSubscription?.cancel();
    _statsSubscription = null;
  }

  Future<void> _disconnect() async {
    try {
      await SingBox.instance.disconnect();
      await _statsSubscription?.cancel();

      if (!mounted) return;

      setState(() {
        _connected = false;
        _connecting = false;
        _resetConnection();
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

    setState(() => _hasUnreadMessage = false);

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

      if (!opened) _message('Could not open WhatsApp.');
    } catch (_) {
      _message('Could not open WhatsApp.');
    }
  }

  Widget _statCard(
    String label,
    String value, {
    IconData? icon,
    Color valueColor = Colors.white,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: blue.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: muted,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: cyan, size: 20),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _speedPanel() {
    return Container(
      decoration: BoxDecoration(
        color: panel.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: blue.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(17, 15, 17, 13),
            child: Text(
              'LIVE SPEED',
              style: TextStyle(
                color: muted,
                fontSize: 13,
                letterSpacing: 1,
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
                  'DOWNLOAD',
                  _download,
                  Icons.arrow_downward_rounded,
                  cyan,
                ),
              ),
              Container(
                width: 1,
                height: 82,
                color: blue.withValues(alpha: 0.2),
              ),
              Expanded(
                child: _speedItem(
                  'UPLOAD',
                  _upload,
                  Icons.arrow_upward_rounded,
                  green,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _speedItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 16,
      ),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 23),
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

  Widget _connectionButton() {
    final Color activeColor = _connected
        ? green
        : _connecting
            ? orange
            : blue;

    return GestureDetector(
      onTap: _connect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        width: 190,
        height: 190,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: activeColor.withValues(alpha: 0.09),
          border: Border.all(
            color: activeColor,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: activeColor.withValues(alpha: 0.17),
              blurRadius: _connected ? 38 : 25,
              spreadRadius: 3,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_connecting)
              SizedBox(
                width: 165,
                height: 165,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: orange.withValues(alpha: 0.8),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'P',
                  style: TextStyle(
                    color: blue,
                    fontSize: 90,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 8),
                if (_connecting || _connected)
                  Text(
                    _timerText,
                    style: const TextStyle(
                      color: green,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: cyan,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  Widget _accountDetails() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: panel.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: blue.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          _detailRow('Customer', _accountName),
          _detailRow('Account expiry', _expiry),
          _detailRow('Traffic allowance', _quota),
          _detailRow('Traffic used', _used),
          _detailRow('Traffic remaining', _remaining),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: muted,
                fontSize: 12,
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

  @override
  Widget build(BuildContext context) {
    final connectionLabel = _connected
        ? 'CONNECTED'
        : _connecting
            ? 'CONNECTING...'
            : 'DISCONNECTED';

    final connectionColor = _connected
        ? green
        : _connecting
            ? orange
            : blue;

    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: RefreshIndicator(
          color: cyan,
          backgroundColor: panel,
          onRefresh: () => _refreshSession(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 30),
            children: [
              Row(
                children: [
                  const Spacer(),
                  const Text(
                    'PRIME NET ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'VPN',
                    style: TextStyle(
                      color: blue,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: blue.withValues(alpha: 0.3),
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
                            size: 25,
                          ),
                          if (_hasUnreadMessage)
                            const Positioned(
                              right: -2,
                              top: -2,
                              child: CircleAvatar(
                                radius: 4,
                                backgroundColor: gold,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 40),

              Center(child: _connectionButton()),

              const SizedBox(height: 25),

              Center(
                child: Text(
                  connectionLabel,
                  style: TextStyle(
                    color: connectionColor,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              Center(
                child: Text(
                  _loading
                      ? 'Loading your account...'
                      : _statusMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),

              const SizedBox(height: 29),

              Row(
                children: [
                  Expanded(
                    child: _statCard(
                      'SERVER',
                      _serverName,
                      icon: Icons.public_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _statCard(
                      'PING',
                      _ping,
                      icon: Icons.network_ping_rounded,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 17),

              _speedPanel(),

              const SizedBox(height: 25),

              _sectionTitle('ACCOUNT'),

              _accountDetails(),

              const SizedBox(height: 25),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _contactSeller,
                  icon: const Icon(Icons.support_agent_rounded),
                  label: const Text('CONTACT SELLER'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: gold,
                    side: BorderSide(
                      color: gold.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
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
