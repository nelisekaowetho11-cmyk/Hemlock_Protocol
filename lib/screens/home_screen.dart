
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
  static const Color red = Color(0xFFFF5B68);

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';

  static const String whatsappUrl =
      'https://wa.me/27728582891';

  Timer? _refreshTimer;

  bool _loading = true;
  bool _connecting = false;
  bool _connected = false;
  bool _hasUnreadMessage = false;

  String _deviceId = '';
  String _token = '';

  String _accountName = 'PrimeNet Customer';
  String _accountStatus = 'Checking account...';
  String _statusMessage = 'Connecting to PrimeNet panel...';

  String _serverName = 'No configuration loaded';
  String _serverAddress = 'Not available';
  String _protocol = 'Not available';

  String _expiry = 'Not available';
  String _quota = 'Not available';
  String _used = 'Not available';
  String _remaining = 'Not available';

  String _customMessage = '';

  int _quotaBytes = 0;
  int _usedBytes = 0;

  Map<String, dynamic> _config = {};
  Map<String, dynamic> _account = {};

  bool get _accountCanConnect {
    final status = _accountStatus.toLowerCase().trim();

    return status == 'active' ||
        status == 'success' ||
        status == 'connected';
  }

  @override
  void initState() {
    super.initState();

    _initializeHome();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshSession(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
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

      _token =
          prefs.getString('primenet_session_token') ??
          prefs.getString('primenet_token') ??
          '';

      if (_deviceId.isEmpty) {
        throw Exception(
          'Device ID is missing. Open Settings and activate your account.',
        );
      }

      if (_token.isEmpty) {
        final savedActivation =
            prefs.getString('primenet_trial_activation');

        if (savedActivation != null &&
            savedActivation.isNotEmpty) {
          try {
            final decoded = jsonDecode(savedActivation);

            if (decoded is Map) {
              _token = _findToken(decoded);
            }
          } catch (_) {}
        }
      }

      // Recover a missing session token using the panel config endpoint.
      if (_token.isEmpty) {
        final activation = await _request(
          '/api/client/config',
          method: 'POST',
          body: {
            'device_id': _deviceId,
          },
          includeAuthorization: false,
        );

        _token = _findToken(activation);

        if (_token.isEmpty) {
          throw Exception(
            'The panel did not provide a session token. '
            'Please activate your account again in Settings.',
          );
        }

        await prefs.setString(
          'primenet_session_token',
          _token,
        );
      }

      await _refreshSession();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _accountStatus = 'Unavailable';
        _statusMessage = _cleanError(error);
      });
    }
  }

  String _findToken(Map<dynamic, dynamic> data) {
    final direct = data['session_token'] ??
        data['access_token'] ??
        data['token'];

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
    bool includeAuthorization = true,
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

      request.headers.set(
        'X-Device-Id',
        _deviceId,
      );

      request.headers.set(
        'X-Device-Name',
        Platform.isAndroid
            ? 'Android device'
            : 'Mobile device',
      );

      request.headers.set(
        'X-Device-Platform',
        Platform.operatingSystem,
      );

      if (includeAuthorization && _token.isNotEmpty) {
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

      Map<String, dynamic> data = {};

      try {
        final decoded = jsonDecode(responseBody);

        if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        throw Exception(
          'The PrimeNet panel returned an invalid response.',
        );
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

      if (data['success'] == false) {
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'The panel rejected the request.')
              .toString(),
        );
      }

      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _refreshSession({
    bool silent = false,
  }) async {
    if (_deviceId.isEmpty || _token.isEmpty) return;

    try {
      final data = await _request(
        '/api/client/session',
      );

      final returnedConfig = data['config'];

      if (returnedConfig is! Map) {
        throw Exception(
          'The panel did not return a valid VPN configuration.',
        );
      }

      final config =
          Map<String, dynamic>.from(returnedConfig);

      final status =
          (data['status'] ?? 'Unknown').toString();

      final quotaBytes =
          _toInt(data['quota_bytes']);

      final usedBytes =
          _toInt(data['traffic_used_bytes']);

      final unlimited = quotaBytes <= 0;

      final remainingBytes = unlimited
          ? 0
          : (quotaBytes - usedBytes).clamp(0, quotaBytes);

      final protocol = (
        config['protocol'] ??
        data['protocol'] ??
        'Unknown'
      ).toString().toUpperCase();

      final server = (
        config['server'] ??
        config['address'] ??
        ''
      ).toString();

      final port = (
        config['port'] ??
        ''
      ).toString();

      final serverAddress = server.isEmpty
          ? 'Not available'
          : port.isEmpty
              ? server
              : '$server:$port';

      final name = (
        config['name'] ??
        config['tag'] ??
        protocol
      ).toString();

      final prefs = await SharedPreferences.getInstance();

      final wasRead =
          prefs.getBool('primenet_message_read') ?? false;

      final customMessage =
          (data['custom_message'] ?? '').toString();

      if (!mounted) return;

      setState(() {
        _account = data;
        _config = config;

        _accountName = (
          data['account_name'] ??
          'PrimeNet Customer'
        ).toString();

        _accountStatus = status;

        _expiry = (
          data['expires'] ??
          'Not available'
        ).toString();

        _quotaBytes = quotaBytes;
        _usedBytes = usedBytes;

        _quota = unlimited
            ? 'Unlimited'
            : _formatBytes(quotaBytes);

        _used = _formatBytes(usedBytes);

        _remaining = unlimited
            ? 'Unlimited'
            : _formatBytes(remainingBytes);

        _customMessage = customMessage;

        _hasUnreadMessage =
            customMessage.isNotEmpty && !wasRead;

        _protocol = protocol;
        _serverName = name;
        _serverAddress = serverAddress;

        _loading = false;

        if (_accountCanConnect) {
          _statusMessage = 'Your account is ready';
        } else {
          _statusMessage = status;
        }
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

  int _toInt(dynamic value) {
    if (value is int) return value;

    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';

    const units = [
      'B',
      'KB',
      'MB',
      'GB',
      'TB',
    ];

    double value = bytes.toDouble();
    int index = 0;

    while (value >= 1024 && index < units.length - 1) {
      value /= 1024;
      index++;
    }

    return '${value.toStringAsFixed(2)} ${units[index]}';
  }

  String _decodeBase64(String value) {
    var input = value
        .trim()
        .replaceAll('-', '+')
        .replaceAll('_', '/');

    while (input.length % 4 != 0) {
      input += '=';
    }

    return utf8.decode(base64.decode(input));
  }

  Map<String, dynamic> _decodeVmess(String link) {
    final encoded = link.substring('vmess://'.length);

    dynamic decoded;

    try {
      decoded = jsonDecode(_decodeBase64(encoded));
    } catch (_) {
      throw Exception('Invalid VMess configuration.');
    }

    if (decoded is! Map) {
      throw Exception('Invalid VMess configuration.');
    }

    final data = Map<String, dynamic>.from(decoded);

    return {
      'protocol': 'VMESS',
      'server': data['add'] ?? '',
      'port': _toInt(data['port']),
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

      final protocol = value.startsWith('vless://')
          ? 'VLESS'
          : 'TROJAN';

      return {
        'protocol': protocol,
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

    String userInfo = uri.userInfo;

    if (userInfo.isEmpty) {
      final raw = link
          .substring(5)
          .split('#')
          .first
          .split('?')
          .first;

      final decoded = _decodeBase64(raw);
      final at = decoded.lastIndexOf('@');

      if (at < 0) {
        throw Exception(
          'Invalid Shadowsocks configuration.',
        );
      }

      userInfo = decoded.substring(0, at);

      final address = decoded.substring(at + 1);
      final addressUri = Uri.parse('ss://$address');

      final credentials = userInfo.split(':');

      if (credentials.length < 2) {
        throw Exception(
          'Invalid Shadowsocks credentials.',
        );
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
      throw Exception(
        'Invalid Shadowsocks credentials.',
      );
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

  Map<String, dynamic> _normalizeConfig(
    Map<String, dynamic> source,
  ) {
    // The panel normally returns the decoded configuration map.
    // This also accepts a configuration link if one is returned.
    final link = (
      source['link'] ??
      source['config_link'] ??
      ''
    ).toString();

    if (link.isNotEmpty) {
      return _decodeLink(link);
    }

    final nested = source['config'];

    if (nested is Map) {
      return _normalizeConfig(
        Map<String, dynamic>.from(nested),
      );
    }

    final result = Map<String, dynamic>.from(source);

    result['protocol'] =
        (result['protocol'] ?? '').toString().toUpperCase();

    result['server'] =
        (result['server'] ?? result['address'] ?? '').toString();

    result['port'] = _toInt(result['port']);

    result['secret'] =
        (result['secret'] ?? result['uuid'] ?? '').toString();

    result['transport'] =
        (result['transport'] ?? 'tcp').toString().toLowerCase();

    result['security'] =
        (result['security'] ?? 'none').toString().toLowerCase();

    result['sni'] = (result['sni'] ?? '').toString();
    result['path'] = (result['path'] ?? '/').toString();
    result['host'] = (result['host'] ?? '').toString();
    result['flow'] = (result['flow'] ?? '').toString();

    result['public_key'] =
        (result['public_key'] ?? '').toString();

    result['short_id'] =
        (result['short_id'] ?? '').toString();

    result['fingerprint'] =
        (result['fingerprint'] ?? '').toString();

    result['alpn'] =
        (result['alpn'] ?? '').toString();

    result['service_name'] =
        (result['service_name'] ?? '').toString();

    result['method'] =
        (result['method'] ?? '').toString();

    return result;
  }

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> source,
  ) {
    final config = _normalizeConfig(source);

    final protocol =
        (config['protocol'] ?? '').toString().toUpperCase();

    final server =
        (config['server'] ?? '').toString().trim();

    final port = _toInt(config['port']);

    final secret =
        (config['secret'] ?? '').toString().trim();

    if (server.isEmpty || port <= 0 || port > 65535) {
      throw Exception(
        'The panel server address or port is invalid.',
      );
    }

    if (secret.isEmpty) {
      throw Exception(
        'The panel configuration is missing its credentials.',
      );
    }

    if (config['proxy'] == true) {
      throw Exception(
        'This configuration requires proxy support. '
        'The current Home Screen cannot safely apply its proxy settings.',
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
      throw Exception(
        'Unsupported protocol: $protocol',
      );
    }

    final security =
        (config['security'] ?? 'none').toString().toLowerCase();

    if (security == 'tls' || security == 'reality') {
      final sni = (config['sni'] ?? '').toString();

      if (sni.isEmpty) {
        throw Exception(
          'The TLS server name is missing from the panel configuration.',
        );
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
          throw Exception(
            'The Reality public key is missing.',
          );
        }

        tls['reality'] = {
          'enabled': true,
          'public_key': publicKey,
          'short_id':
              (config['short_id'] ?? '').toString(),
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
        throw Exception(
          'The gRPC service name is missing.',
        );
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
        'XHTTP is not supported by this Home Screen configuration.',
      );
    } else if (transport != 'tcp' && transport.isNotEmpty) {
      throw Exception(
        'Unsupported transport: $transport',
      );
    }

    if (config['mux'] == true &&
        protocol != 'SHADOWSOCKS') {
      outbound['multiplex'] = {
        'enabled': true,
      };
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

    if (!_accountCanConnect) {
      _message(_statusMessage);
      return;
    }

    if (_config.isEmpty) {
      _message(
        'Your panel account has no VPN configuration.',
      );
      return;
    }

    setState(() {
      _connecting = true;
      _statusMessage = 'Preparing panel configuration...';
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

      final valid = await SingBox.instance.validateConfig(
        configuration,
      );

      if (valid == false) {
        throw Exception(
          'The VPN configuration failed validation.',
        );
      }

      await SingBox.instance.connect(
        configuration,
        timeout: const Duration(seconds: 45),
      );

      if (!mounted) return;

      final connected = SingBox.instance.isConnected;

      setState(() {
        _connected = connected;
        _connecting = false;
        _statusMessage = connected
            ? 'VPN connected'
            : 'Connection was not confirmed';
      });

      if (!connected) {
        _message(
          'The VPN did not confirm a connection.',
        );
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _connecting = false;
        _connected = false;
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

    await prefs.setBool(
      'primenet_message_read',
      true,
    );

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

  Widget _statLine(
    String label,
    String value, {
    Color color = cyan,
  }) {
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
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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

  Widget _informationCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: blue.withValues(alpha: 0.13),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(title),
          ...children,
        ],
      ),
    );
  }

  Widget _trafficProgress() {
    final progress = _quotaBytes <= 0
        ? 0.0
        : (_usedBytes / _quotaBytes).clamp(0.0, 1.0);

    return Column(
      children: [
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: _quotaBytes <= 0 ? null : progress,
            minHeight: 6,
            backgroundColor: navy,
            valueColor: const AlwaysStoppedAnimation<Color>(
              cyan,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _connected
        ? green
        : _accountCanConnect
            ? cyan
            : red;

    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: RefreshIndicator(
          color: cyan,
          backgroundColor: panel,
          onRefresh: () => _refreshSession(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              20,
              17,
              20,
              30,
            ),
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: gold,
                    size: 30,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'PRIMENET VPN',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _openNotifications,
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          color: Colors.white,
                          size: 27,
                        ),
                        if (_hasUnreadMessage)
                          Positioned(
                            right: -1,
                            top: -1,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: gold,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 30),

              Center(
                child: GestureDetector(
                  onTap: _connect,
                  child: AnimatedContainer(
                    duration: const Duration(
                      milliseconds: 250,
                    ),
                    width: 174,
                    height: 174,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: statusColor.withValues(
                        alpha: 0.12,
                      ),
                      border: Border.all(
                        color: statusColor,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(
                            alpha: 0.18,
                          ),
                          blurRadius: 30,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: Center(
                      child: _connecting
                          ? const CircularProgressIndicator(
                              color: cyan,
                              strokeWidth: 3,
                            )
                          : Icon(
                              Icons.power_settings_new_rounded,
                              color: statusColor,
                              size: 75,
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Center(
                child: Text(
                  _connecting
                      ? 'CONNECTING'
                      : _connected
                          ? 'CONNECTED'
                          : 'TAP TO CONNECT',
                  style: TextStyle(
                    color: statusColor,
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

              const SizedBox(height: 28),

              _informationCard(
                title: 'ACCOUNT INFORMATION',
                children: [
                  _statLine(
                    'Customer',
                    _accountName,
                  ),
                  _statLine(
                    'Account status',
                    _accountStatus,
                    color: _accountCanConnect
                        ? green
                        : red,
                  ),
                  _statLine(
                    'Account expiry',
                    _expiry,
                  ),
                  _statLine(
                    'Traffic allowance',
                    _quota,
                  ),
                  _statLine(
                    'Traffic used',
                    _used,
                  ),
                  _statLine(
                    'Traffic remaining',
                    _remaining,
                  ),
                  _trafficProgress(),
                ],
              ),

              const SizedBox(height: 17),

              _informationCard(
                title: 'PANEL SERVER CONFIGURATION',
                children: [
                  _statLine(
                    'Server',
                    _serverName,
                  ),
                  _statLine(
                    'Address',
                    _serverAddress,
                  ),
                  _statLine(
                    'Protocol',
                    _protocol,
                  ),
                  _statLine(
                    'Transport',
                    (_config['transport'] ?? 'Not available')
                        .toString()
                        .toUpperCase(),
                  ),
                  _statLine(
                    'Security',
                    (_config['security'] ?? 'Not available')
                        .toString()
                        .toUpperCase(),
                  ),
                  _statLine(
                    'Multiplex',
                    _config['mux'] == true
                        ? 'Enabled'
                        : 'Disabled',
                  ),
                ],
              ),

              const SizedBox(height: 22),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _contactSeller,
                  icon: const Icon(
                    Icons.support_agent_rounded,
                  ),
                  label: const Text(
                    'CONTACT SELLER',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: gold,
                    side: BorderSide(
                      color: gold.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Center(
                child: Text(
                  'PRIMENET VPN • SECURE CONNECTION',
                  style: TextStyle(
                    color: muted.withValues(alpha: 0.8),
                    fontSize: 9,
                    letterSpacing: 1,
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
