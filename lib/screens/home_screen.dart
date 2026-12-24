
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
  static const String _cachedSessionKey = 'primenet_cached_session';
  static const String _cachedTokenKey = 'primenet_cached_token';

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
  bool _hasUnreadMessage = false;
  bool _refreshing = false;
  bool _sessionRejected = false;

  String _deviceId = '';
  String _token = '';
  String _download = '0 KB/s';
  String _upload = '0 KB/s';
  String _connectionTime = '00:00:00';
  String _ping = '-- ms';
  String _customMessage = '';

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
      const Duration(seconds: 60),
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
      await _loadCachedSession();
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

  Future<void> _loadCachedSession() async {
    final prefs = await SharedPreferences.getInstance();

    final cachedToken = prefs.getString(_cachedTokenKey);
    final currentToken =
        prefs.getString('primenet_session_token') ??
        prefs.getString('primenet_token') ??
        '';

    if (currentToken.isNotEmpty &&
        cachedToken != null &&
        cachedToken != currentToken) {
      await prefs.remove(_cachedSessionKey);
      await prefs.remove(_cachedTokenKey);
      return;
    }

    final raw = prefs.getString(_cachedSessionKey);
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;

      final data = Map<String, dynamic>.from(decoded);
      final normalized = _normalizeSession(data);

      if (normalized == null) return;

      final profile = normalized['profile'];
      final config = normalized['config'];

      if (profile is! Map || config is! Map) return;

      final message =
          (profile['custom_message'] ?? profile['note'] ?? '')
              .toString();

      final read = prefs.getBool('primenet_message_read') ?? false;

      if (!mounted) return;

      setState(() {
        _account = normalized;
        _config = Map<String, dynamic>.from(config);
        _customMessage = message;
        _hasUnreadMessage = message.isNotEmpty && !read;
      });
    } catch (_) {
      await prefs.remove(_cachedSessionKey);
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
          _schedulePing();
        } else if (name == 'connecting') {
          setState(() {
            _connecting = true;
            _connected = false;
          });
        } else if (name == 'disconnecting') {
          setState(() => _connecting = true);
        } else if (name == 'disconnected') {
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

        setState(() {
          _download = _formatSpeed(_number(s.downloadSpeed));
          _upload = _formatSpeed(_number(s.uploadSpeed));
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

    for (final key in [
      'data',
      'session',
      'result',
      'account',
      'user',
      'client',
    ]) {
      final nested = data[key];

      if (nested is Map) {
        final found = _findToken(nested);
        if (found.isNotEmpty) return found;
      }
    }

    return '';
  }

  Future<Map<String, dynamic>> _request(String path) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final uri = Uri.parse('$panelUrl$path');

      final request = await client.getUrl(uri).timeout(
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

      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));

      Map<String, dynamic> data;

      try {
        final decoded = jsonDecode(body);

        if (decoded is! Map) {
          throw Exception('Invalid panel response.');
        }

        data = Map<String, dynamic>.from(decoded);
      } catch (_) {
        throw HttpException(
          'Panel returned an invalid response '
          '(HTTP ${response.statusCode}).',
        );
      }

      if (response.statusCode == 401 ||
          response.statusCode == 403) {
        throw _SessionRejectedException(
          (data['message'] ??
                  data['error'] ??
                  data['code'] ??
                  'Your account session is no longer valid.')
              .toString(),
        );
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw HttpException(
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

  Map<String, dynamic>? _normalizeSession(
    Map<String, dynamic> data,
  ) {
    final rawProfile = data['profile'];

    if (rawProfile is! Map) return null;

    final profile = Map<String, dynamic>.from(rawProfile);

    final status =
        (profile['status'] ?? '').toString().toLowerCase();

    final bool canConnect = profile.containsKey('can_connect')
        ? profile['can_connect'] == true
        : status == 'active' || status == 'enabled';

    final servers = data['servers'];
    if (servers is! List || servers.isEmpty) return null;

    final first = servers.first;
    if (first is! Map) return null;

    final server = Map<String, dynamic>.from(first);
    final rawOutbound = server['outbound'];

    if (rawOutbound is! Map) return null;

    final outbound = Map<String, dynamic>.from(rawOutbound);

    // The panel can provide proxy + VPN outbounds on the server,
    // or provide the list at the top level of the session response.
    dynamic rawOutbounds =
        server['outbounds'] ?? data['outbounds'];

    final suppliedOutbounds = <Map<String, dynamic>>[];

    if (rawOutbounds is List) {
      for (final item in rawOutbounds) {
        if (item is Map) {
          suppliedOutbounds.add(
            Map<String, dynamic>.from(item),
          );
        }
      }
    }

    // Ensure the main VPN outbound is always included.
    final mainTag =
        (outbound['tag'] ?? 'primenet').toString();

    final hasMain = suppliedOutbounds.any(
      (item) => (item['tag'] ?? '').toString() == mainTag,
    );

    if (!hasMain) {
      suppliedOutbounds.add(outbound);
    }

    final config = <String, dynamic>{
      'server': server['address'] ?? outbound['server'] ?? '',
      'port': server['port'] ?? outbound['server_port'] ?? '',
      'protocol': server['protocol'] ?? outbound['type'] ?? '',
      'outbound': outbound,
      'outbounds': suppliedOutbounds,
      'tag': mainTag,
      'can_connect': canConnect,
    };

    return {
      ...data,
      'profile': profile,
      'config': config,
      'status': status,
      'can_connect': canConnect,
      'custom_message':
          profile['custom_message'] ?? profile['note'] ?? '',
    };
  }

  Future<void> _saveCachedSession(
    Map<String, dynamic> data,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      _cachedSessionKey,
      jsonEncode(data),
    );

    await prefs.setString(_cachedTokenKey, _token);
  }

  Future<void> _clearRejectedSession() async {
    _sessionRejected = true;

    final prefs = await SharedPreferences.getInstance();

    await prefs.remove('primenet_session_token');
    await prefs.remove('primenet_token');
    await prefs.remove('primenet_trial_activation');
    await prefs.remove('primenet_trial_activated');
    await prefs.remove(_cachedSessionKey);
    await prefs.remove(_cachedTokenKey);

    _token = '';

    try {
      if (SingBox.instance.isConnected) {
        await SingBox.instance.disconnect();
      }
    } catch (_) {}

    if (!mounted) return;

    setState(() {
      _account = {};
      _config = {};
      _customMessage = '';
      _hasUnreadMessage = false;
      _loading = false;
    });

    _resetConnection();
    _showError(
      'Your account session is no longer active. Activate a valid account.',
    );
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
        throw _SessionRejectedException(
          (data['error'] ?? 'Your session is not active.').toString(),
        );
      }

      final normalized = _normalizeSession(data);

      if (normalized == null) {
        throw Exception(
          'The panel did not return a usable VPN server configuration.',
        );
      }

      final profile =
          Map<String, dynamic>.from(normalized['profile'] as Map);

      final config =
          Map<String, dynamic>.from(normalized['config'] as Map);

      final status =
          (profile['status'] ?? '').toString().toLowerCase();

      final canConnect = normalized['can_connect'] == true;

      if (!canConnect ||
          status == 'quota_reached' ||
          status == 'expired' ||
          status == 'inactive' ||
          status == 'revoked') {
        if (SingBox.instance.isConnected) {
          await SingBox.instance.disconnect();
        }

        _resetConnection();
      }

      final prefs = await SharedPreferences.getInstance();

      final message = (normalized['custom_message'] ?? '').toString();

      final messageRead =
          prefs.getBool('primenet_message_read') ?? false;

      await _saveCachedSession(normalized);

      if (!mounted) return;

      _sessionRejected = false;

      setState(() {
        _config = config;
        _account = normalized;
        _customMessage = message;
        _hasUnreadMessage =
            message.isNotEmpty && !messageRead;
        _loading = false;
      });
    } on _SessionRejectedException {
      await _clearRejectedSession();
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

  Map<String, dynamic> _buildOutbound(
    Map<String, dynamic> config,
  ) {
    final supplied = config['outbound'];

    if (supplied is! Map) {
      throw Exception(
        'The panel did not provide a VPN outbound configuration.',
      );
    }

    final outbound = Map<String, dynamic>.from(supplied);

    if ((outbound['tag'] ?? '').toString().isEmpty) {
      outbound['tag'] = 'primenet';
    }

    final type = (outbound['type'] ?? '').toString();

    if (![
      'vless',
      'vmess',
      'trojan',
      'shadowsocks',
    ].contains(type)) {
      throw Exception('Unsupported panel outbound type: $type');
    }

    if ((outbound['server'] ?? '').toString().isEmpty) {
      throw Exception('Panel VPN server address is missing.');
    }

    final port = int.tryParse(
      (outbound['server_port'] ?? '').toString(),
    );

    if (port == null || port < 1 || port > 65535) {
      throw Exception('Panel VPN server port is invalid.');
    }

    if (type == 'vless' || type == 'vmess') {
      final uuid = (outbound['uuid'] ?? '').toString();
      final compact = uuid.replaceAll('-', '');

      if (!RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(compact)) {
        throw Exception('Panel returned an invalid UUID.');
      }
    }

    if (type == 'trojan' &&
        (outbound['password'] ?? '').toString().isEmpty) {
      throw Exception('Panel returned missing Trojan credentials.');
    }

    if (type == 'shadowsocks') {
      if ((outbound['method'] ?? '').toString().isEmpty ||
          (outbound['password'] ?? '').toString().isEmpty) {
        throw Exception(
          'Panel returned incomplete Shadowsocks credentials.',
        );
      }
    }

    return outbound;
  }

  List<Map<String, dynamic>> _buildOutbounds(
    Map<String, dynamic> config,
    Map<String, dynamic> mainOutbound,
  ) {
    final result = <Map<String, dynamic>>[];
    final seenTags = <String>{};

    final raw = config['outbounds'];

    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;

        final outbound = Map<String, dynamic>.from(item);
        final type = (outbound['type'] ?? '').toString();

        if (type.isEmpty) continue;

        // Direct and block are added below to avoid duplicate tags.
        if (type == 'direct' || type == 'block') continue;

        var tag = (outbound['tag'] ?? '').toString().trim();

        if (tag.isEmpty) {
          tag = type == 'http' || type == 'socks'
              ? 'prime-proxy'
              : 'primenet';
          outbound['tag'] = tag;
        }

        if (seenTags.contains(tag)) {
          // The explicit main VPN outbound takes priority.
          if (tag == (mainOutbound['tag'] ?? 'primenet').toString()) {
            result.removeWhere(
              (existing) =>
                  (existing['tag'] ?? '').toString() == tag,
            );
            result.add(mainOutbound);
          }
          continue;
        }

        seenTags.add(tag);
        result.add(outbound);
      }
    }

    final mainTag =
        (mainOutbound['tag'] ?? 'primenet').toString();

    // Ensure the main VPN outbound is present and is the trusted
    // version supplied in the dedicated outbound field.
    result.removeWhere(
      (item) => (item['tag'] ?? '').toString() == mainTag,
    );
    result.add(mainOutbound);

    // These are the only two automatically-added local outbounds.
    result.removeWhere(
      (item) =>
          (item['tag'] ?? '').toString() == 'direct' ||
          (item['tag'] ?? '').toString() == 'block',
    );

    result.add({
      'type': 'direct',
      'tag': 'direct',
    });

    result.add({
      'type': 'block',
      'tag': 'block',
    });

    return result;
  }

  Map<String, dynamic> _buildConfiguration(
    Map<String, dynamic> config,
  ) {
    final outbound = _buildOutbound(config);
    final tag = (outbound['tag'] ?? 'primenet').toString();

    final outbounds = _buildOutbounds(config, outbound);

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
            'detour': tag,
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
        'final': tag,
      },
    };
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

    final profile = _account['profile'];
    final profileMap = profile is Map
        ? Map<String, dynamic>.from(profile)
        : <String, dynamic>{};

    final status =
        (profileMap['status'] ?? '').toString().toLowerCase();

    final canConnect = _account['can_connect'] == true &&
        (status == 'active' || status == 'enabled');

    if (!canConnect || _sessionRejected) {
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

    try {
      final session = await _request('/api/client/session');

      final normalized = _normalizeSession(session);

      if (normalized == null ||
          normalized['can_connect'] != true) {
        throw const _SessionRejectedException(
          'Your account is not permitted to connect.',
        );
      }

      final latestProfile = normalized['profile'];
      if (latestProfile is! Map) {
        throw Exception('The panel returned an invalid account profile.');
      }

      final latestStatus =
          (latestProfile['status'] ?? '').toString().toLowerCase();

      if (latestStatus != 'active' && latestStatus != 'enabled') {
        throw const _SessionRejectedException(
          'Your account is not active.',
        );
      }

      await _saveCachedSession(normalized);

      final latestConfig =
          Map<String, dynamic>.from(normalized['config'] as Map);

      final configuration =
          jsonEncode(_buildConfiguration(latestConfig));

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
        _config = latestConfig;
        _account = normalized;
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
        _schedulePing();
      } else {
        _showError('The VPN tunnel did not establish a connection.');
      }
    } on _SessionRejectedException {
      await _clearRejectedSession();
    } catch (e) {
      _resetConnection();
      _showError('Connection failed: $e');
    }
  }

  Future<void> _disconnect() async {
    _pingTimer?.cancel();

    try {
      await SingBox.instance.disconnect();
    } catch (e) {
      _showError('Disconnect error: $e');
    }

    _resetConnection();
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

class _SessionRejectedException implements Exception {
  final String message;

  const _SessionRejectedException(this.message);

  @override
  String toString() => message;
}
