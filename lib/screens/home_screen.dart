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

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';
  static const String _cachedSessionKey =
      'primenet_cached_session';
  static const String _cachedTokenKey =
      'primenet_cached_token';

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
  bool _statsRequestRunning = false;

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

      await _loadCredentials();
      await _loadCachedSession();
      await _refreshSession(silent: true);

      if (SingBox.instance.isConnected && mounted) {
        setState(() {
          _connected = true;
          _connecting = false;
          _connectionStartedAt ??= DateTime.now();
        });

        _readCurrentStats();
        _schedulePing();
      }
    } catch (e) {
      if (mounted && _config.isEmpty) {
        _showError('Initialization failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadCredentials() async {
    final prefs = await SharedPreferences.getInstance();

    _deviceId = prefs.getString('primenet_device_id') ?? '';

    _token = prefs.getString('primenet_session_token') ??
        prefs.getString('primenet_token') ??
        prefs.getString(_cachedTokenKey) ??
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

    if (_token.isNotEmpty) {
      await prefs.setString('primenet_session_token', _token);
    }
  }

  Future<void> _loadCachedSession() async {
    final prefs = await SharedPreferences.getInstance();

    final cachedToken = prefs.getString(_cachedTokenKey);

    if (cachedToken != null &&
        cachedToken.isNotEmpty &&
        _token.isNotEmpty &&
        cachedToken != _token) {
      await prefs.remove(_cachedSessionKey);
      await prefs.remove(_cachedTokenKey);
      return;
    }

    final raw = prefs.getString(_cachedSessionKey);

    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! Map) return;

      final normalized = _normalizeSession(
        Map<String, dynamic>.from(decoded),
      );

      if (normalized == null) return;

      final profile = normalized['profile'];
      final config = normalized['config'];

      if (profile is! Map || config is! Map) return;

      final status =
          (profile['status'] ?? '').toString().toLowerCase();

      if (!_isActiveStatus(status) ||
          normalized['can_connect'] != true) {
        return;
      }

      final message =
          (profile['custom_message'] ??
                  profile['note'] ??
                  '')
              .toString();

      final read =
          prefs.getBool('primenet_message_read') ?? false;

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

  bool _isActiveStatus(String status) =>
      status == 'active' || status == 'enabled';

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

          _readCurrentStats();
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
      onError: (e) {
        _showError('VPN status error: $e');
      },
    );

    _statsSubscription =
        SingBox.instance.watchConnectionStats().listen(
      (stats) {
        _applyTrafficStats(stats);
      },
      onError: (e) {
        debugPrint('PrimeNet traffic statistics error: $e');
      },
    );

    _stateSubscription =
        SingBox.instance.watchConnectionState().listen(
      (state) {
        if (!mounted) return;

        try {
          final dynamic currentState = state;
          final startedAt = currentState.startedAt;

          if (startedAt is DateTime &&
              startedAt != DateTime(1970)) {
            _connectionStartedAt = startedAt;
          }

          final error = currentState.error;

          if (error != null &&
              error.toString().trim().isNotEmpty &&
              !_connecting) {
            _showError('VPN error: $error');
          }
        } catch (_) {}
      },
      onError: (e) {
        debugPrint('PrimeNet connection state error: $e');
      },
    );
  }

  Future<void> _readCurrentStats() async {
    if (!mounted ||
        _statsRequestRunning ||
        !SingBox.instance.isConnected) {
      return;
    }

    _statsRequestRunning = true;

    try {
      final stats = await SingBox.instance.getConnectionStats(
        timeout: const Duration(seconds: 3),
      );

      if (!mounted || !SingBox.instance.isConnected) return;

      _applyTrafficStats(stats);
    } catch (e) {
      debugPrint('PrimeNet initial stats error: $e');
    } finally {
      _statsRequestRunning = false;
    }
  }

  void _applyTrafficStats(dynamic stats) {
    if (!mounted || stats == null) return;

    final tunnelIsConnected =
        SingBox.instance.isConnected || _connected;

    if (!tunnelIsConnected) return;

    try {
      final downloadBytesPerSecond =
          _number(stats.downloadSpeed);

      final uploadBytesPerSecond =
          _number(stats.uploadSpeed);

      if (!downloadBytesPerSecond.isFinite ||
          !uploadBytesPerSecond.isFinite) {
        return;
      }

      final download = _formatSpeed(
        downloadBytesPerSecond < 0
            ? 0
            : downloadBytesPerSecond,
      );

      final upload = _formatSpeed(
        uploadBytesPerSecond < 0
            ? 0
            : uploadBytesPerSecond,
      );

      if (_download == download &&
          _upload == upload &&
          _connected) {
        return;
      }

      setState(() {
        _connected = true;
        _connecting = false;
        _download = download;
        _upload = upload;
      });
    } catch (e) {
      debugPrint('PrimeNet could not read traffic stats: $e');
    }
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

    _statsRequestRunning = false;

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
      return '${(bytes / 1024).toStringAsFixed(1)} KB/s';
    }

    if (bytes < 1073741824) {
      return '${(bytes / 1048576).toStringAsFixed(2)} MB/s';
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
      if (mounted) {
        setState(() {
          _ping = '-- ms';
          _pingRunning = false;
        });
      } else {
        _pingRunning = false;
      }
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
      'activation',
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

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    return const {
      'true',
      '1',
      'yes',
      'enabled',
      'active',
    }.contains(
      value?.toString().trim().toLowerCase() ?? '',
    );
  }

  String _firstString(
    Map<dynamic, dynamic> data,
    List<String> keys, [
    String fallback = '',
  ]) {
    for (final key in keys) {
      final value = data[key];

      if (value != null &&
          value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return fallback;
  }

  Future<Map<String, dynamic>> _request(String path) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..idleTimeout = const Duration(seconds: 30);

    try {
      final uri = Uri.parse('$panelUrl$path');

      final request = await client.getUrl(uri).timeout(
        const Duration(seconds: 35),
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

      if (_token.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_token',
        );
      }

      final response = await request.close().timeout(
        const Duration(seconds: 35),
      );

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      Map<String, dynamic> data;

      try {
        final decoded = jsonDecode(body);

        if (decoded is! Map) {
          throw const FormatException(
            'Invalid panel response.',
          );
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
                  'The panel could not verify this session.')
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
    } on TimeoutException {
      throw TimeoutException(
        'The panel did not respond in time. '
        'Your saved account has been kept.',
      );
    } on SocketException {
      throw const SocketException(
        'The panel could not be reached. '
        'Check your internet connection.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic>? _findVpnOutbound(
    Map<String, dynamic> server,
    Map<String, dynamic> data,
  ) {
    final direct = server['outbound'];

    if (direct is Map) {
      return Map<String, dynamic>.from(direct);
    }

    final candidates = <dynamic>[
      server['outbounds'],
      data['outbounds'],
    ];

    for (final candidate in candidates) {
      if (candidate is! List) continue;

      for (final item in candidate) {
        if (item is! Map) continue;

        final type =
            (item['type'] ?? '').toString().toLowerCase();

        if (_supportedType(type)) {
          return Map<String, dynamic>.from(item);
        }
      }
    }

    final type =
        (server['type'] ?? '').toString().toLowerCase();

    if (_supportedType(type)) {
      return Map<String, dynamic>.from(server);
    }

    final oldConfig = data['config'];

    if (oldConfig is Map) {
      final oldType =
          (oldConfig['type'] ?? '').toString().toLowerCase();

      if (_supportedType(oldType)) {
        return Map<String, dynamic>.from(oldConfig);
      }
    }

    return null;
  }

  bool _supportedType(String type) =>
      const {
        'vless',
        'vmess',
        'trojan',
        'shadowsocks',
      }.contains(type);

  Map<String, dynamic>? _normalizeSession(
    Map<String, dynamic> data,
  ) {
    dynamic rawProfile = data['profile'];

    if (rawProfile is! Map) {
      rawProfile = {
        'status': data['status'] ?? '',
        'can_connect': data['can_connect'] ?? false,
        'custom_message': data['custom_message'] ?? '',
        'expires': data['expires'] ?? '',
        'quota_bytes': data['quota_bytes'] ?? 0,
        'traffic_used_bytes':
            data['traffic_used_bytes'] ?? 0,
      };
    }

    final profile = Map<String, dynamic>.from(rawProfile);

    final status =
        (profile['status'] ?? data['status'] ?? '')
            .toString()
            .toLowerCase();

    final canConnect = profile.containsKey('can_connect')
        ? _asBool(profile['can_connect'])
        : data.containsKey('can_connect')
            ? _asBool(data['can_connect'])
            : _isActiveStatus(status);

    dynamic rawServers = data['servers'];
    Map<String, dynamic>? server;

    if (rawServers is List && rawServers.isNotEmpty) {
      final first = rawServers.first;

      if (first is Map) {
        server = Map<String, dynamic>.from(first);
      }
    }

    if (server == null && data['config'] is Map) {
      server = Map<String, dynamic>.from(
        data['config'] as Map,
      );
    }

    if (server == null) return null;

    final outbound = _findVpnOutbound(server, data);

    if (outbound == null) return null;

    final rawOutbounds =
        server['outbounds'] ?? data['outbounds'];

    final suppliedOutbounds =
        <Map<String, dynamic>>[];

    if (rawOutbounds is List) {
      for (final item in rawOutbounds) {
        if (item is Map) {
          suppliedOutbounds.add(
            Map<String, dynamic>.from(item),
          );
        }
      }
    }

    final mainTag =
        (outbound['tag'] ?? 'primenet').toString();

    final hasMain = suppliedOutbounds.any(
      (item) =>
          (item['tag'] ?? '').toString() == mainTag,
    );

    if (!hasMain) {
      suppliedOutbounds.add(outbound);
    }

    final serverAddress = _firstString(
      server,
      ['server', 'address', 'server_address'],
      (outbound['server'] ?? '').toString(),
    );

    final serverPort = server['server_port'] ??
        server['port'] ??
        outbound['server_port'] ??
        '';

    final protocol = _firstString(
      server,
      ['protocol'],
      (outbound['type'] ?? '').toString(),
    );

    final config = <String, dynamic>{
      'server': serverAddress,
      'port': serverPort,
      'protocol': protocol,
      'outbound': outbound,
      'outbounds': suppliedOutbounds,
      'tag': mainTag,
      'can_connect': canConnect,
    };

    return {
      ...data,
      'profile': profile,
      'servers': data['servers'] is List
          ? data['servers']
          : [server],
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

    if (_token.isNotEmpty) {
      await prefs.setString(_cachedTokenKey, _token);
    }
  }

  Future<void> _applySession(
    Map<String, dynamic> normalized,
  ) async {
    final config = Map<String, dynamic>.from(
      normalized['config'] as Map,
    );

    final prefs = await SharedPreferences.getInstance();

    final message =
        (normalized['custom_message'] ?? '').toString();

    final read =
        prefs.getBool('primenet_message_read') ?? false;

    if (!mounted) return;

    setState(() {
      _account = normalized;
      _config = config;
      _customMessage = message;
      _hasUnreadMessage = message.isNotEmpty && !read;
      _loading = false;
      _sessionRejected = false;
    });
  }

  bool _hasUsableCachedSession() {
    if (_sessionRejected ||
        _config.isEmpty ||
        _account.isEmpty) {
      return false;
    }

    final profile = _account['profile'];

    if (profile is! Map) return false;

    final status =
        (profile['status'] ?? '').toString().toLowerCase();

    final permitted = _account.containsKey('can_connect')
        ? _asBool(_account['can_connect'])
        : _asBool(profile['can_connect']);

    return permitted && _isActiveStatus(status);
  }

  Future<void> _clearRejectedCache() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove(_cachedSessionKey);
    await prefs.remove(_cachedTokenKey);

    if (mounted) {
      setState(() {
        _account = {};
        _config = {};
        _customMessage = '';
        _hasUnreadMessage = false;
        _sessionRejected = true;
      });
    }
  }

  Future<void> _refreshSession({
    bool silent = false,
  }) async {
    if (_refreshing) return;

    _refreshing = true;

    try {
      await _loadCredentials();

      if (_deviceId.isEmpty || _token.isEmpty) {
        if (mounted) {
          setState(() => _loading = false);
        }

        return;
      }

      final data = await _request('/api/client/session');

      if (data['success'] == false) {
        throw _SessionRejectedException(
          (data['error'] ??
                  data['message'] ??
                  'The panel did not confirm the account.')
              .toString(),
        );
      }

      final normalized = _normalizeSession(data);

      if (normalized == null) {
        throw Exception(
          'The panel did not return a usable VPN configuration.',
        );
      }

      final profile = normalized['profile'];

      final status = profile is Map
          ? (profile['status'] ?? '')
              .toString()
              .toLowerCase()
          : '';

      if (normalized['can_connect'] != true ||
          !_isActiveStatus(status)) {
        if (status == 'expired' ||
            status == 'inactive' ||
            status == 'revoked' ||
            status == 'quota_reached' ||
            normalized['can_connect'] != true) {
          if (SingBox.instance.isConnected) {
            await SingBox.instance.disconnect();
          }

          _resetConnection();
          await _clearRejectedCache();
        }

        return;
      }

      await _saveCachedSession(normalized);
      await _applySession(normalized);
    } on _SessionRejectedException catch (e) {
      await _clearRejectedCache();

      if (!silent) {
        _showError('Panel session check failed: ${e.message}');
      }
    } catch (e) {
      if (!_hasUsableCachedSession() && mounted) {
        setState(() => _loading = false);

        if (!silent) {
          _showError('Unable to load account: $e');
        }
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } finally {
      _refreshing = false;
    }
  }

  String _value(
    Map<String, dynamic> data,
    String key, [
    String fallback = '',
  ]) =>
      (data[key] ?? fallback).toString().trim();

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

    if ((outbound['tag'] ?? '').toString().trim().isEmpty) {
      outbound['tag'] = 'primenet';
    }

    final type =
        (outbound['type'] ?? '').toString().toLowerCase();

    if (!_supportedType(type)) {
      throw Exception(
        'Unsupported panel outbound type: $type',
      );
    }

    if ((outbound['server'] ?? '').toString().trim().isEmpty) {
      throw Exception('Panel VPN server address is missing.');
    }

    final port = int.tryParse(
      (outbound['server_port'] ?? '').toString(),
    );

    if (port == null || port < 1 || port > 65535) {
      throw Exception('Panel VPN server port is invalid.');
    }

    if (type == 'vless' || type == 'vmess') {
      final uuid = (outbound['uuid'] ??
              outbound['id'] ??
              outbound['password'] ??
              '')
          .toString()
          .trim();

      if (uuid.isEmpty) {
        throw Exception(
          'Panel returned missing $type credentials.',
        );
      }

      outbound['uuid'] = uuid;
    }

    if (type == 'trojan') {
      final password = (outbound['password'] ??
              outbound['uuid'] ??
              outbound['secret'] ??
              '')
          .toString();

      if (password.isEmpty) {
        throw Exception(
          'Panel returned missing Trojan credentials.',
        );
      }

      outbound['password'] = password;
    }

    if (type == 'shadowsocks') {
      final method = (outbound['method'] ?? '').toString();

      final password =
          (outbound['password'] ?? outbound['secret'] ?? '')
              .toString();

      if (method.isEmpty || password.isEmpty) {
        throw Exception(
          'Panel returned incomplete Shadowsocks credentials.',
        );
      }

      outbound['password'] = password;
    }

    return outbound;
  }

  List<Map<String, dynamic>> _buildOutbounds(
    Map<String, dynamic> config,
    Map<String, dynamic> mainOutbound,
  ) {
    final result = <Map<String, dynamic>>[];
    final seenTags = <String>{};

    final mainTag =
        (mainOutbound['tag'] ?? 'primenet').toString();

    final raw = config['outbounds'];

    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;

        final outbound = Map<String, dynamic>.from(item);

        final type =
            (outbound['type'] ?? '').toString().toLowerCase();

        if (type.isEmpty ||
            type == 'direct' ||
            type == 'block') {
          continue;
        }

        var tag = (outbound['tag'] ?? '').toString().trim();

        if (tag.isEmpty) {
          tag = type == 'http' || type == 'socks'
              ? 'prime-proxy'
              : 'primenet';

          outbound['tag'] = tag;
        }

        if (tag == mainTag) continue;

        if (seenTags.add(tag)) {
          result.add(outbound);
        }
      }
    }

    result.add(mainOutbound);
    result.add({'type': 'direct', 'tag': 'direct'});
    result.add({'type': 'block', 'tag': 'block'});

    final availableTags = result
        .map((item) => (item['tag'] ?? '').toString())
        .toSet();

    final detour =
        (mainOutbound['detour'] ?? '').toString().trim();

    if (detour.isNotEmpty &&
        !availableTags.contains(detour)) {
      throw Exception(
        'The panel configuration requires proxy "$detour", '
        'but did not send that proxy outbound.',
      );
    }

    return result;
  }

  Map<String, dynamic> _buildConfiguration(
    Map<String, dynamic> config,
  ) {
    final outbound = _buildOutbound(config);

    final tag =
        (outbound['tag'] ?? 'primenet').toString();

    final outbounds = _buildOutbounds(
      config,
      outbound,
    );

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

  Future<Map<String, dynamic>> _getSessionForConnection() async {
    await _loadCredentials();

    if (_deviceId.isEmpty || _token.isEmpty) {
      if (_hasUsableCachedSession()) {
        return _account;
      }

      throw Exception(
        'Saved account credentials are missing. '
        'Open Settings and check activation.',
      );
    }

    try {
      final data = await _request('/api/client/session');

      if (data['success'] == false) {
        throw _SessionRejectedException(
          (data['error'] ??
                  data['message'] ??
                  'The panel did not confirm the account.')
              .toString(),
        );
      }

      final normalized = _normalizeSession(data);

      if (normalized == null) {
        throw Exception(
          'The panel did not return a usable VPN configuration.',
        );
      }

      final profile = normalized['profile'];

      if (profile is! Map) {
        throw Exception(
          'The panel returned an invalid account profile.',
        );
      }

      final status =
          (profile['status'] ?? '').toString().toLowerCase();

      if (normalized['can_connect'] != true ||
          !_isActiveStatus(status)) {
        await _clearRejectedCache();

        throw _SessionRejectedException(
          'The panel reports that this account is not '
          'currently allowed to connect.',
        );
      }

      await _saveCachedSession(normalized);
      await _applySession(normalized);

      return normalized;
    } on _SessionRejectedException {
      await _clearRejectedCache();
      rethrow;
    } catch (_) {
      if (_hasUsableCachedSession()) {
        return _account;
      }

      rethrow;
    }
  }

  Future<void> _connect() async {
    if (_connecting) return;

    if (_connected) {
      await _disconnect();
      return;
    }

    if (_loading && _config.isEmpty) {
      _showError('Your VPN account is still loading.');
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
      final session = await _getSessionForConnection();

      final profile = session['profile'];

      if (profile is! Map) {
        throw Exception('The saved account profile is invalid.');
      }

      final status =
          (profile['status'] ?? '').toString().toLowerCase();

      final canConnect = session['can_connect'] == true ||
          _asBool(profile['can_connect']);

      if (!canConnect || !_isActiveStatus(status)) {
        throw Exception(
          'Your account is not active according to the panel session.',
        );
      }

      final latestConfig = Map<String, dynamic>.from(
        session['config'] as Map,
      );

      final configuration = jsonEncode(
        _buildConfiguration(latestConfig),
      );

      // Validate the complete sing-box configuration.
      await SingBox.instance.checkConfig(configuration);

      // Do not let previously saved routing rules override
      // the complete configuration supplied by the panel.
      await SingBox.instance.connect(
        configuration,
        applyRules: false,
        timeout: const Duration(seconds: 45),
      );

      if (!mounted) return;

      final connected = SingBox.instance.isConnected;

      setState(() {
        _config = latestConfig;
        _account = session;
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
        _readCurrentStats();
        _schedulePing();
      } else {
        _showError(
          'The VPN tunnel did not establish a connection.',
        );
      }
    } on _SessionRejectedException catch (e) {
      _resetConnection();
      _showError(e.message);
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
    final ringColor =
        _connected ? green : (_connecting ? orange : blue);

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
    final color =
        _connected ? green : (_connecting ? orange : blue);

    final text = _connected
        ? 'CONNECTED'
        : (_connecting ? 'CONNECTING...' : 'DISCONNECTED');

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
              style: TextStyle(
                color: muted,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Text(
                  '🇿🇦',
                  style: TextStyle(fontSize: 25),
                ),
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
                                      decoration: const BoxDecoration(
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
                    child: _connectionButton(
                      circleSize.toDouble(),
                    ),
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
