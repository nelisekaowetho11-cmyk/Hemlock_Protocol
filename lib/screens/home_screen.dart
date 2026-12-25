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
  Timer? _usageTimer;

  StreamSubscription<dynamic>? _statusSubscription;
  StreamSubscription<dynamic>? _statsSubscription;
  StreamSubscription<dynamic>? _stateSubscription;

  bool _loading = true;
  bool _connecting = false;
  bool _connected = false;
  bool _pingRunning = false;
  bool _hasUnreadMessage = false;
  bool _refreshing = false;
  bool _usageReporting = false;

  String _deviceId = '';
  String _token = '';
  String _download = '0 KB/s';
  String _upload = '0 KB/s';
  String _connectionTime = '00:00:00';
  String _ping = '-- ms';
  String _customMessage = '';
  String _usageSessionId = '';

  int _latestUploadTotal = 0;
  int _latestDownloadTotal = 0;
  int _reportedUploadTotal = 0;
  int _reportedDownloadTotal = 0;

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
    _usageTimer?.cancel();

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
      await _refreshSession();
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showError('Initialization failed: $e');
      }
    }
  }

  Future<void> _loadCredentials() async {
    final prefs = await SharedPreferences.getInstance();

    _deviceId = prefs.getString('primenet_device_id') ?? '';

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
  }

  void _listenToVpn() {
    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();

    _statusSubscription =
        SingBox.instance.watchConnectionStatus().listen(
      (status) {
        if (!mounted) return;

        final name =
            status.toString().split('.').last.toLowerCase();

        if (name == 'connected') {
          setState(() {
            _connected = true;
            _connecting = false;
            _connectionStartedAt ??= DateTime.now();
          });

          _startUsageTimer();
          _schedulePing();
        } else if (name == 'connecting') {
          setState(() {
            _connecting = true;
            _connected = false;
          });
        } else if (name == 'disconnecting') {
          setState(() => _connecting = true);
        } else if (name == 'disconnected') {
          _stopUsageTimer();
          _resetConnection();
        }
      },
      onError: (e) => _showError('VPN status error: $e'),
    );

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen(
      (stats) {
        if (!mounted || !_connected) return;

        final dynamic s = stats;

        var uploadTotal = _latestUploadTotal;
        var downloadTotal = _latestDownloadTotal;

        try {
          uploadTotal = _number(s.uploadTotal).round();
        } catch (_) {}

        try {
          downloadTotal = _number(s.downloadTotal).round();
        } catch (_) {}

        if (uploadTotal < 0) uploadTotal = 0;
        if (downloadTotal < 0) downloadTotal = 0;

        setState(() {
          _download = _formatSpeed(_number(s.downloadSpeed));
          _upload = _formatSpeed(_number(s.uploadSpeed));
          _latestUploadTotal = uploadTotal;
          _latestDownloadTotal = downloadTotal;
        });
      },
      onError: (_) {},
    );

    _stateSubscription =
        SingBox.instance.watchConnectionState().listen(
      (state) {
        if (!mounted) return;

        try {
          final dynamic s = state;
          final startedAt = s.startedAt;

          if (startedAt is DateTime &&
              startedAt != DateTime(1970)) {
            _connectionStartedAt = startedAt;
          }
        } catch (_) {}
      },
      onError: (_) {},
    );
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade800,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  void _resetConnection() {
    if (!mounted) return;

    _pingTimer?.cancel();

    setState(() {
      _connecting = false;
      _connected = false;
      _pingRunning = false;
      _connectionStartedAt = null;
      _connectionTime = '00:00:00';
      _download = '0 KB/s';
      _upload = '0 KB/s';
      _ping = '-- ms';
    });
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatSpeed(double bytes) {
    if (bytes < 1024) {
      return '${bytes.toStringAsFixed(0)} B/s';
    }
    if (bytes < 1048576) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB/s';
    }
    if (bytes < 1073741824) {
      return '${(bytes / 1048576).toStringAsFixed(1)} MB/s';
    }
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB/s';
  }

  String _formatDuration(Duration duration) {
    final h = duration.inHours.toString().padLeft(2, '0');
    final m =
        (duration.inMinutes % 60).toString().padLeft(2, '0');
    final s =
        (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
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
    if (!_connected || _pingRunning) return;

    _pingTimer?.cancel();
    _pingRunning = true;

    if (mounted) {
      setState(() => _ping = '-- ms');
    }

    _pingTimer = Timer(
      const Duration(seconds: 2),
      _measurePing,
    );
  }

  Future<void> _measurePing() async {
    if (!mounted || !_connected) {
      _pingRunning = false;
      return;
    }

    final server = _value(_config, 'server');
    final port = int.tryParse(_value(_config, 'port')) ?? 0;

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
    final watch = Stopwatch()..start();

    try {
      socket = await Socket.connect(
        server,
        port,
        timeout: const Duration(seconds: 5),
      );

      watch.stop();

      if (!mounted || !_connected) {
        _pingRunning = false;
        return;
      }

      setState(() {
        _ping = '${watch.elapsedMilliseconds} ms';
        _pingRunning = false;
      });
    } catch (_) {
      if (!mounted) {
        _pingRunning = false;
        return;
      }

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

  Future<Map<String, dynamic>> _request(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final uri = Uri.parse('$panelUrl$path');

      final request = body == null
          ? await client.getUrl(uri).timeout(
              const Duration(seconds: 20),
            )
          : await client.postUrl(uri).timeout(
              const Duration(seconds: 20),
            );

      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );
      request.headers.set('X-Device-Id', _deviceId);
      request.headers.set('X-Device-Name', 'Android device');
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
        const Duration(seconds: 20),
      );

      final responseBody = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));

      Map<String, dynamic> data;

      try {
        final decoded = jsonDecode(responseBody);

        if (decoded is! Map) {
          throw Exception('Invalid panel response.');
        }

        data = Map<String, dynamic>.from(decoded);
      } catch (_) {
        throw Exception(
          'Panel returned an invalid response '
          '(HTTP ${response.statusCode}).',
        );
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'Panel request failed.')
              .toString(),
        );
      }

      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _refreshSession({bool silent = false}) async {
    if (_refreshing) return;

    _refreshing = true;

    try {
      await _loadCredentials();

      if (_deviceId.isEmpty || _token.isEmpty) {
        if (mounted) {
          setState(() {
            _loading = false;
            _config = {};
            _account = {};
          });
        }
        return;
      }

      final data = await _request('/api/client/session');

      if (data['success'] == false) {
        throw Exception(
          data['message'] ?? 'Your session is not active.',
        );
      }

      final profile = data['profile'] is Map
          ? Map<String, dynamic>.from(data['profile'])
          : <String, dynamic>{};

      Map<String, dynamic> config = {};

      final directConfig = data['config'];

      if (directConfig is Map) {
        config = Map<String, dynamic>.from(directConfig);
      } else {
        final servers = data['servers'];

        if (servers is List && servers.isNotEmpty) {
          final firstServer = servers.first;

          if (firstServer is Map) {
            final outbound = firstServer['outbound'];

            if (outbound is Map) {
              config = Map<String, dynamic>.from(outbound);
            }
          }
        }
      }

      if (config.isEmpty) {
        throw Exception(
          'Panel did not return a usable VPN configuration.',
        );
      }

      final prefs = await SharedPreferences.getInstance();

      final message = (
        data['custom_message'] ??
        profile['custom_message'] ??
        ''
      ).toString();

      final messageRead =
          prefs.getBool('primenet_message_read') ?? false;

      if (!mounted) return;

      setState(() {
        _config = config;
        _account = data;
        _customMessage = message;
        _hasUnreadMessage =
            message.isNotEmpty && !messageRead;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      if (!silent) {
        setState(() => _loading = false);
        _showError('Unable to load account: $e');
      }
    } finally {
      _refreshing = false;
    }
  }

  String _value(
    Map<String, dynamic> data,
    String key, [
    String fallback = '',
  ]) {
    return (data[key] ?? fallback).toString().trim();
  }

  bool _enabled(dynamic value) {
    if (value == true) return true;

    final text =
        value?.toString().trim().toLowerCase() ?? '';

    return text == 'true' ||
        text == '1' ||
        text == 'yes' ||
        text == 'enabled';
  }

  String _normalizeUuid(String value) {
    final compact = value.trim().replaceAll('-', '');

    if (!RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(compact)) {
      throw Exception('Invalid VLESS/VMess UUID.');
    }

    return '${compact.substring(0, 8)}-'
        '${compact.substring(8, 12)}-'
        '${compact.substring(12, 16)}-'
        '${compact.substring(16, 20)}-'
        '${compact.substring(20, 32)}';
  }

  int _validatedPort(String value, String label) {
    final port = int.tryParse(value);

    if (port == null || port < 1 || port > 65535) {
      throw Exception('Invalid $label port.');
    }

    return port;
  }

  Map<String, String> _parsePayloadHeaders(String payload) {
    if (payload.trim().isEmpty) {
      return <String, String>{};
    }

    final normalized = payload
        .replaceAll(
          RegExp(r'\[crlf\]', caseSensitive: false),
          '\n',
        )
        .replaceAll(r'\r\n', '\n')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');

    final lines = normalized
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      throw Exception('The proxy payload is empty.');
    }

    final validRequestLine = RegExp(
      r'^CONNECT\s+\[host_port\]\s+HTTP/1\.[01]$',
      caseSensitive: false,
    ).hasMatch(lines.first);

    if (!validRequestLine) {
      throw Exception(
        'Unsupported payload request line. '
        'Use CONNECT [host_port] HTTP/1.1.',
      );
    }

    final headers = <String, String>{};

    for (final line in lines.skip(1)) {
      final separator = line.indexOf(':');

      if (separator <= 0) {
        throw Exception('Invalid payload header: $line');
      }

      final name = line.substring(0, separator).trim();
      final value = line.substring(separator + 1).trim();

      if (name.isEmpty || value.isEmpty) {
        throw Exception('Invalid payload header: $line');
      }

      if (!RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$")
          .hasMatch(name)) {
        throw Exception('Invalid HTTP header name: $name');
      }

      if (value.contains('\r') || value.contains('\n')) {
        throw Exception('Invalid HTTP header value: $name');
      }

      final lower = name.toLowerCase();

      if (lower == 'content-length' ||
          lower == 'transfer-encoding' ||
          lower == 'connection' ||
          lower == 'proxy-authorization') {
        throw Exception('Unsupported payload header: $name');
      }

      headers[name] = value;
    }

    return headers;
  }

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> config,
  ) {
    // The client_api.py endpoint may already return a complete
    // sing-box outbound. Use it without rebuilding its credentials.
    if (config.containsKey('type') &&
        config.containsKey('server') &&
        config.containsKey('server_port')) {
      final outbound = Map<String, dynamic>.from(config);
      outbound['tag'] = 'primenet';
      return outbound;
    }

    var protocol = _value(config, 'protocol').toUpperCase();

    if (protocol == 'SS') {
      protocol = 'SHADOWSOCKS';
    }

    final server = _value(config, 'server');
    final port = _validatedPort(
      _value(config, 'port'),
      'VPN server',
    );
    final secret = _value(config, 'secret');

    if (server.isEmpty) {
      throw Exception('VPN server address is missing.');
    }

    if (secret.isEmpty) {
      throw Exception('VPN credentials are missing.');
    }

    final outbound = <String, dynamic>{
      'tag': 'primenet',
      'server': server,
      'server_port': port,
    };

    switch (protocol) {
      case 'VLESS':
        outbound['type'] = 'vless';
        outbound['uuid'] = _normalizeUuid(secret);

        final flow = _value(config, 'flow');
        if (flow.isNotEmpty) {
          outbound['flow'] = flow;
        }
        break;

      case 'TROJAN':
        outbound['type'] = 'trojan';
        outbound['password'] = secret;
        break;

      case 'VMESS':
        outbound['type'] = 'vmess';
        outbound['uuid'] = _normalizeUuid(secret);
        outbound['security'] =
            _value(config, 'method', 'auto');
        outbound['alter_id'] = 0;
        break;

      case 'SHADOWSOCKS':
        outbound['type'] = 'shadowsocks';
        outbound['method'] =
            _value(config, 'method', 'aes-128-gcm');
        outbound['password'] = secret;
        break;

      default:
        throw Exception('Unsupported VPN protocol: $protocol');
    }

    final security =
        _value(config, 'security', 'none').toLowerCase();

    if (security == 'tls' || security == 'reality') {
      if (protocol == 'SHADOWSOCKS') {
        throw Exception(
          'TLS/Reality settings are not supported '
          'for this Shadowsocks configuration.',
        );
      }

      if (security == 'reality' && protocol != 'VLESS') {
        throw Exception('Reality is supported only for VLESS.');
      }

      final sni = _value(
        config,
        'sni',
        _value(config, 'server_name'),
      );

      if (sni.isEmpty) {
        throw Exception('TLS server name is missing.');
      }

      final tls = <String, dynamic>{
        'enabled': true,
        'server_name': sni,
      };

      final alpn = _value(config, 'alpn');

      if (alpn.isNotEmpty) {
        tls['alpn'] = alpn
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }

      final fingerprint = _value(config, 'fingerprint');

      if (fingerprint.isNotEmpty) {
        tls['utls'] = {
          'enabled': true,
          'fingerprint': fingerprint,
        };
      }

      if (_enabled(config['allow_insecure'])) {
        tls['insecure'] = true;
      }

      if (security == 'reality') {
        final publicKey = _value(
          config,
          'public_key',
          _value(config, 'pbk'),
        );

        if (publicKey.isEmpty) {
          throw Exception('Reality public key is missing.');
        }

        tls['reality'] = {
          'enabled': true,
          'public_key': publicKey,
          'short_id': _value(
            config,
            'short_id',
            _value(config, 'sid'),
          ),
        };
      }

      outbound['tls'] = tls;
    } else if (security != 'none' && security.isNotEmpty) {
      throw Exception('Unsupported security type: $security');
    }

    if (protocol == 'TROJAN' &&
        security != 'tls' &&
        security != 'reality') {
      throw Exception('Trojan requires TLS security.');
    }

    final transport =
        _value(config, 'transport', 'tcp').toLowerCase();

    if (transport == 'ws') {
      final host = _value(config, 'host');

      outbound['transport'] = {
        'type': 'ws',
        'path': _value(config, 'path', '/'),
        if (host.isNotEmpty) 'headers': {'Host': host},
      };
    } else if (transport == 'grpc') {
      final serviceName = _value(config, 'service_name');

      if (serviceName.isEmpty) {
        throw Exception('gRPC service name is missing.');
      }

      outbound['transport'] = {
        'type': 'grpc',
        'service_name': serviceName,
      };
    } else if (transport == 'httpupgrade') {
      outbound['transport'] = {
        'type': 'httpupgrade',
        'path': _value(config, 'path', '/'),
        if (_value(config, 'host').isNotEmpty)
          'host': _value(config, 'host'),
      };
    } else if (transport == 'http' || transport == 'h2') {
      outbound['transport'] = {
        'type': 'http',
        'path': _value(config, 'path', '/'),
        if (_value(config, 'host').isNotEmpty)
          'host': _value(config, 'host'),
      };
    } else if (transport != 'tcp' && transport.isNotEmpty) {
      throw Exception('Unsupported transport: $transport');
    }

    if (_enabled(config['mux']) &&
        protocol != 'SHADOWSOCKS') {
      outbound['multiplex'] = {
        'enabled': true,
      };
    }

    return outbound;
  }

  Map<String, dynamic> _buildProxyOutbound(
    Map<String, dynamic> config,
    String protocol,
  ) {
    final proxyAddress = _value(config, 'proxy_address');

    if (proxyAddress.isEmpty) {
      throw Exception('Proxy address is missing.');
    }

    final proxyUri = Uri.tryParse(
      proxyAddress.contains('://')
          ? proxyAddress
          : 'http://$proxyAddress',
    );

    if (proxyUri == null ||
        proxyUri.host.isEmpty ||
        proxyUri.port < 1 ||
        proxyUri.port > 65535) {
      throw Exception('Invalid HTTP proxy address.');
    }

    final payload = _value(config, 'payload');

    if (payload.isNotEmpty &&
        protocol != 'VLESS' &&
        protocol != 'TROJAN') {
      throw Exception(
        'Custom CONNECT payload is supported here '
        'for VLESS and Trojan accounts.',
      );
    }

    final headers = _parsePayloadHeaders(payload);

    final proxy = <String, dynamic>{
      'type': 'http',
      'tag': 'primenet-proxy',
      'server': proxyUri.host,
      'server_port': proxyUri.port,
    };

    if (proxyUri.userInfo.isNotEmpty) {
      final credentials = proxyUri.userInfo.split(':');

      proxy['username'] =
          Uri.decodeComponent(credentials.first);

      if (credentials.length > 1) {
        proxy['password'] = Uri.decodeComponent(
          credentials.sublist(1).join(':'),
        );
      }
    }

    if (proxyUri.scheme.toLowerCase() == 'https') {
      proxy['tls'] = {
        'enabled': true,
        'server_name': proxyUri.host,
      };
    } else if (proxyUri.scheme.toLowerCase() != 'http') {
      throw Exception('Unsupported proxy scheme.');
    }

    if (headers.isNotEmpty) {
      proxy['headers'] = headers;
    }

    return proxy;
  }

  Map<String, dynamic> _buildConfiguration(
    Map<String, dynamic> config,
  ) {
    final outbound = _buildOutbound(config);

    // An outbound returned by the panel already contains its
    // protocol, TLS, transport, proxy and payload settings.
    final isPanelOutbound =
        config.containsKey('type') &&
        config.containsKey('server_port');

    final outbounds = <Map<String, dynamic>>[];

    if (!isPanelOutbound) {
      var protocol = _value(config, 'protocol').toUpperCase();
      if (protocol == 'SS') protocol = 'SHADOWSOCKS';

      final proxyEnabled = _enabled(config['proxy']);
      final payload = _value(config, 'payload');

      if (!proxyEnabled && payload.isNotEmpty) {
        throw Exception(
          'A payload was supplied but proxy is disabled. '
          'Enable proxy in the panel or remove the payload.',
        );
      }

      if (proxyEnabled) {
        if (protocol != 'VLESS' && protocol != 'TROJAN') {
          throw Exception(
            'Proxy with custom payload is only supported '
            'for VLESS and Trojan accounts.',
          );
        }

        final proxy = _buildProxyOutbound(config, protocol);
        outbounds.add(proxy);
        outbound['detour'] = 'primenet-proxy';
      }
    }

    outbounds.add(outbound);

    outbounds.addAll([
      {
        'type': 'direct',
        'tag': 'direct',
      },
      {
        'type': 'block',
        'tag': 'block',
      },
    ]);

    final server = _value(config, 'server');
    final port = config.containsKey('server_port')
        ? _number(config['server_port']).round()
        : int.tryParse(_value(config, 'port')) ?? 0;

    if (server.isEmpty || port < 1 || port > 65535) {
      throw Exception('The panel VPN server address or port is invalid.');
    }

    return {
      'log': {
        'level': 'warn',
        'timestamp': false,
      },
      'dns': {
        'servers': [
          {
            'type': 'udp',
            'tag': 'remote-dns',
            'server': '1.1.1.1',
            'server_port': 53,
            'detour': 'primenet',
          },
          {
            'type': 'local',
            'tag': 'local-dns',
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
      'outbounds': outbounds,
      'route': {
        'rules': [
          {
            'protocol': 'dns',
            'action': 'hijack-dns',
          },
        ],
        'auto_detect_interface': true,
        'final': 'primenet',
      },
    };
  }

  void _startUsageTimer() {
    _usageTimer?.cancel();

    _usageTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _reportUsage(),
    );
  }

  void _stopUsageTimer() {
    _usageTimer?.cancel();
    _usageTimer = null;
  }

  Future<void> _reportUsage({bool force = false}) async {
    if (_usageReporting || _usageSessionId.isEmpty) return;
    if (!force && !_connected) return;

    final upload = _latestUploadTotal;
    final download = _latestDownloadTotal;

    if (!force &&
        upload <= _reportedUploadTotal &&
        download <= _reportedDownloadTotal) {
      return;
    }

    _usageReporting = true;

    try {
      final result = await _request(
        '/api/client/usage',
        body: {
          'device_id': _deviceId,
          'session_id': _usageSessionId,
          'upload_total': upload,
          'download_total': download,
        },
      );

      _reportedUploadTotal =
          upload > _reportedUploadTotal
              ? upload
              : _reportedUploadTotal;

      _reportedDownloadTotal =
          download > _reportedDownloadTotal
              ? download
              : _reportedDownloadTotal;

      final quotaReached =
          result['quota_reached'] == true ||
          result['can_connect'] == false;

      if (quotaReached && _connected) {
        _showError('Your account data allowance has been reached.');
        await _disconnect(reportUsage: false);
        await _refreshSession(silent: true);
      }
    } catch (e) {
      // Keep the latest totals so the next report can retry them.
    } finally {
      _usageReporting = false;
    }
  }

  Future<void> _connect() async {
    if (_connecting) return;

    if (_connected) {
      await _disconnect();
      return;
    }

    if (_loading || _config.isEmpty) {
      _showError('Your VPN account is not loaded yet.');
      return;
    }

    final profile = _account['profile'] is Map
        ? Map<String, dynamic>.from(_account['profile'])
        : <String, dynamic>{};

    final status = _value(
      profile.isNotEmpty ? profile : _account,
      'status',
    ).toLowerCase();

    final canConnect =
        _account['can_connect'] == true ||
        profile['can_connect'] == true ||
        status == 'active' ||
        status == 'enabled';

    if (!canConnect) {
      _showError('Your VPN account is not active.');
      return;
    }

    setState(() {
      _connecting = true;
      _connected = false;
      _connectionStartedAt = null;
      _connectionTime = '00:00:00';
      _download = '0 KB/s';
      _upload = '0 KB/s';
      _ping = '-- ms';
      _pingRunning = false;
    });

    _pingTimer?.cancel();

    _usageSessionId =
        '${DateTime.now().microsecondsSinceEpoch}-$_deviceId';

    _latestUploadTotal = 0;
    _latestDownloadTotal = 0;
    _reportedUploadTotal = 0;
    _reportedDownloadTotal = 0;

    try {
      final configuration =
          jsonEncode(_buildConfiguration(_config));

      final validationError =
          await SingBox.instance.validateConfig(configuration);

      if (validationError != null &&
          validationError.toString().isNotEmpty) {
        throw Exception(validationError);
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

        if (connected) {
          _connectionStartedAt = DateTime.now();
        } else {
          _connectionStartedAt = null;
          _connectionTime = '00:00:00';
        }
      });

      if (connected) {
        _startUsageTimer();
        _schedulePing();
      } else {
        _showError(
          'The VPN tunnel did not establish a connection.',
        );
      }
    } catch (e) {
      _stopUsageTimer();
      _usageSessionId = '';
      _resetConnection();
      _showError('Connection failed: $e');
    }
  }

  Future<void> _disconnect({bool reportUsage = true}) async {
    _pingTimer?.cancel();
    _stopUsageTimer();

    if (reportUsage) {
      await _reportUsage(force: true);
    }

    try {
      await SingBox.instance.disconnect();
    } catch (e) {
      _showError('Disconnect error: $e');
    }

    _resetConnection();
    _usageSessionId = '';
  }

  Future<void> _openNotifications() async {
    await _refreshSession(silent: true);

    if (!mounted) return;

    final message = _customMessage.isEmpty
        ? 'You have no new messages.'
        : _customMessage;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('primenet_message_read', true);

    if (!mounted) return;

    setState(() => _hasUnreadMessage = false);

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

  Widget _connectionButton(double size) {
    final ringColor = _connected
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
          border: Border.all(color: ringColor, width: 4),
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
        height: 92,
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 12,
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
              style: TextStyle(color: muted, fontSize: 15),
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Text('🇿🇦', style: TextStyle(fontSize: 25)),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'PRIME SERVER',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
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
        height: 92,
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 12,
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
              'SERVER TCP',
              style: TextStyle(color: muted, fontSize: 15),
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
                style: TextStyle(color: muted, fontSize: 15),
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
            child: Icon(icon, color: color, size: 25),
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
            final height = constraints.maxHeight;
            final circleSize =
                (height * 0.27).clamp(150.0, 200.0);

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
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
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration:
                                          const BoxDecoration(
                                        color: orange,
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
                  ),
                  SizedBox(height: height * 0.055),
                  Center(
                    child: _connectionButton(circleSize),
                  ),
                  SizedBox(height: height * 0.025),
                  _connectionStatus(),
                  SizedBox(height: height * 0.025),
                  Row(
                    children: [
                      _serverCard(),
                      const SizedBox(width: 12),
                      _pingCard(),
                    ],
                  ),
                  SizedBox(height: height * 0.018),
                  _speedPanel(),
                  const Spacer(),
                  const Text(
                    'CREATED BY - NELISEKA AND R.MUKHETHWA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
