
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
  static const Color orange = Color(0xFFFFC247);

  static const String panelUrl = 'https://primenet-vpn.onrender.com';
  static const String _cachedSessionKey = 'primenet_cached_session';
  static const String _cachedTokenKey = 'primenet_cached_token';

  Timer? _refreshTimer;
  Timer? _clockTimer;
  Timer? _pingTimer;
  Timer? _usageReportTimer;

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
  bool _usageReportRunning = false;
  bool _usageReportQueued = false;
  bool _disconnecting = false;

  String _deviceId = '';
  String _token = '';
  String _download = '0 B';
  String _upload = '0 B';
  String _connectionTime = '00:00:00';
  String _ping = '-- ms';
  String _customMessage = '';
  String _serverLocation = 'Cape Town ZA';
  String _usageSessionId = '';

  int _pendingUploadTotal = 0;
  int _pendingDownloadTotal = 0;

  Completer<void>? _usageReportCompleter;

  Map<String, dynamic> _account = {};
  Map<String, dynamic> _config = {};

  DateTime? _connectionStartedAt;

  Map<String, dynamic> _stringMap(Map<dynamic, dynamic> source) {
    return source.map((key, value) => MapEntry(key.toString(), value));
  }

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
    _usageReportTimer?.cancel();
    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();
    super.dispose();
  }

  String _newUsageSessionId() {
    return '$_deviceId-${DateTime.now().microsecondsSinceEpoch}';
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
        _usageSessionId = _newUsageSessionId();

        setState(() {
          _connected = true;
          _connecting = false;
          _connectionStartedAt ??= DateTime.now();
        });

        await _readCurrentStats();
        _schedulePing();
      }
    } catch (e) {
      if (mounted && _config.isEmpty) {
        _showError('Initialization failed: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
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
      final activation = prefs.getString('primenet_trial_activation');
      if (activation != null && activation.isNotEmpty) {
        try {
          final decoded = jsonDecode(activation);
          if (decoded is Map) _token = _findToken(decoded);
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

      final normalized = _normalizeSession(_stringMap(decoded));
      if (normalized == null) return;

      final profile = normalized['profile'];
      final config = normalized['config'];
      if (profile is! Map || config is! Map) return;

      final status = (profile['status'] ?? '').toString().toLowerCase();
      if (!_isActiveStatus(status) || normalized['can_connect'] != true) {
        return;
      }

      final message =
          (profile['custom_message'] ?? profile['note'] ?? '').toString();
      final read = prefs.getBool('primenet_message_read') ?? false;

      if (!mounted) return;
      setState(() {
        _account = normalized;
        _config = _stringMap(config);
        _customMessage = message;
        _hasUnreadMessage = message.isNotEmpty && !read;
        _serverLocation = _locationFor(normalized, _stringMap(config));
      });
    } catch (_) {
      await prefs.remove(_cachedSessionKey);
    }
  }

  bool _isActiveStatus(String status) {
    return status == 'active' || status == 'enabled';
  }

  bool _isBlockedStatus(String status) {
    return const {
      'inactive',
      'disabled',
      'expired',
      'revoked',
      'killed',
      'blocked',
      'quota_reached',
      'suspended',
      'banned',
      'not_found',
    }.contains(status.toLowerCase());
  }

  void _listenToVpn() {
    _statusSubscription?.cancel();
    _statsSubscription?.cancel();
    _stateSubscription?.cancel();

    _statusSubscription = SingBox.instance.watchConnectionStatus().listen(
      (status) {
        if (!mounted) return;
        final name = status.toString().split('.').last.toLowerCase();

        if (name == 'connected') {
          if (_usageSessionId.isEmpty) {
            _usageSessionId = _newUsageSessionId();
          }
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
            _connectionStartedAt ??= DateTime.now();
          });
        } else if (name == 'disconnecting') {
          setState(() => _connecting = true);
        } else if (name == 'disconnected') {
          _resetConnection();
        }
      },
      onError: (e) => _showError('VPN status error: $e'),
    );

    _statsSubscription = SingBox.instance.watchConnectionStats().listen(
      (stats) {
        if (!mounted) return;
        if (SingBox.instance.isConnected || _connected) {
          _applyTrafficStats(stats);
        }
      },
      onError: (e) {
        debugPrint('PrimeNet statistics error: $e');
      },
    );

    _stateSubscription = SingBox.instance.watchConnectionState().listen(
      (state) {
        if (!mounted) return;
        try {
          final dynamic currentState = state;
          final startedAt = currentState.startedAt;

          if (startedAt is DateTime && startedAt != DateTime(1970)) {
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
    if (!SingBox.instance.isConnected && !_connected) return;

    try {
      final uploadTotal = _totalBytes(stats.uploadTotal);
      final downloadTotal = _totalBytes(stats.downloadTotal);

      _pendingUploadTotal = uploadTotal;
      _pendingDownloadTotal = downloadTotal;

      if (_usageSessionId.isEmpty) {
        _usageSessionId = _newUsageSessionId();
      }

      final download = _formatBytes(downloadTotal);
      final upload = _formatBytes(uploadTotal);

      if (_download == download && _upload == upload && _connected) {
        _scheduleUsageReport();
        return;
      }

      setState(() {
        _connected = true;
        _connecting = false;
        _download = download;
        _upload = upload;
      });
      _scheduleUsageReport();
    } catch (e) {
      debugPrint('PrimeNet traffic reading error: $e');
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    if (bytes < 1024 * 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    return '${(bytes / (1024 * 1024 * 1024 * 1024)).toStringAsFixed(2)} TB';
  }

  void _scheduleUsageReport() {
    if (_usageReportTimer?.isActive ?? false) return;
    _usageReportTimer = Timer(const Duration(seconds: 10), () {
      _usageReportTimer = null;
      unawaited(_sendUsageTotals());
    });
  }

  int _totalBytes(dynamic value) {
    if (value is int) return value < 0 ? 0 : value;
    if (value is num) {
      if (!value.isFinite || value < 0) return 0;
      return value.toInt();
    }

    final parsed = int.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed < 0 ? 0 : parsed;

    final decimal = double.tryParse(value?.toString() ?? '');
    if (decimal == null || !decimal.isFinite || decimal < 0) return 0;
    return decimal.toInt();
  }

  Future<void> _sendUsageTotals({bool force = false}) async {
    if (_deviceId.isEmpty ||
        _token.isEmpty ||
        _usageSessionId.isEmpty ||
        (!SingBox.instance.isConnected && !_connected)) {
      return;
    }

    if (_usageReportRunning) {
      _usageReportQueued = true;
      final running = _usageReportCompleter;
      if (running != null) {
        try {
          await running.future.timeout(const Duration(seconds: 30));
        } catch (_) {}
      }

      if ((force || _usageReportQueued) &&
          mounted &&
          (SingBox.instance.isConnected || _connected)) {
        return _sendUsageTotals(force: force);
      }
      return;
    }

    _usageReportRunning = true;
    _usageReportCompleter = Completer<void>();

    try {
      var attempts = 0;
      do {
        attempts++;
        _usageReportQueued = false;

        final sentUpload = _pendingUploadTotal;
        final sentDownload = _pendingDownloadTotal;
        final sentSessionId = _usageSessionId;

        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 8)
          ..idleTimeout = const Duration(seconds: 10);

        var successful = false;

        try {
          final request = await client
              .postUrl(Uri.parse('$panelUrl/api/client/usage'))
              .timeout(const Duration(seconds: 12));

          request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
          request.headers.set(HttpHeaders.acceptHeader, 'application/json');
          request.headers.set('X-Device-Id', _deviceId);
          request.headers.set('X-Device-Name', 'Android device');
          request.headers.set('X-Device-Platform', Platform.operatingSystem);
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $_token',
          );

          request.write(jsonEncode({
            'device_id': _deviceId,
            'session_id': sentSessionId,
            'upload_total': sentUpload,
            'download_total': sentDownload,
          }));

          final response = await request.close().timeout(
                const Duration(seconds: 15),
              );

          final body = await response
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 10));

          if (response.statusCode >= 200 && response.statusCode < 300) {
            successful = true;
            try {
              final decoded = jsonDecode(body);
              if (decoded is Map) {
                final used = decoded['traffic_used_bytes'];
                if (used != null && mounted) {
                  final profile = _account['profile'];
                  if (profile is Map) {
                    final updatedProfile = _stringMap(profile);
                    updatedProfile['traffic_used_bytes'] = used;
                    setState(() {
                      _account['profile'] = updatedProfile;
                    });
                  }
                }
              }
            } catch (e) {
              debugPrint('PrimeNet usage response parsing error: $e');
            }
          } else {
            debugPrint(
              'PrimeNet usage report failed: HTTP ${response.statusCode} $body',
            );
          }
        } finally {
          client.close(force: true);
        }

        if (!successful) break;

        final newerTotals = _pendingUploadTotal != sentUpload ||
            _pendingDownloadTotal != sentDownload;

        if (newerTotals) _usageReportQueued = true;

        if (!_usageReportQueued ||
            attempts >= 2 ||
            (!SingBox.instance.isConnected && !_connected)) {
          break;
        }
      } while (_usageReportQueued);
    } catch (e) {
      debugPrint('PrimeNet usage reporting error: $e');
    } finally {
      _usageReportRunning = false;
      final completer = _usageReportCompleter;
      _usageReportCompleter = null;

      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }

      if (_usageReportQueued &&
          mounted &&
          (SingBox.instance.isConnected || _connected)) {
        _usageReportQueued = false;
        _scheduleUsageReport();
      }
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
    _usageReportTimer?.cancel();

    setState(() {
      _connecting = false;
      _connected = false;
      _pingRunning = false;
      _connectionStartedAt = null;
      _connectionTime = '00:00:00';
      _download = '0 B';
      _upload = '0 B';
      _ping = '-- ms';
    });

    _usageSessionId = '';
    _pendingUploadTotal = 0;
    _pendingDownloadTotal = 0;
    _usageReportQueued = false;
  }

  String _formatDuration(Duration duration) {
    final h = duration.inHours.toString().padLeft(2, '0');
    final m = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final s = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  void _updateConnectionClock() {
    if (!mounted || (!_connecting && !_connected)) return;
    final started = _connectionStartedAt;
    if (started == null) return;

    setState(() {
      _connectionTime = _formatDuration(DateTime.now().difference(started));
    });
  }

  void _schedulePing() {
    if (!_connected || _pingRunning) return;

    _pingTimer?.cancel();
    _pingRunning = true;
    if (mounted) setState(() => _ping = '-- ms');

    _pingTimer = Timer(const Duration(seconds: 2), _measurePing);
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
        timeout: const Duration(seconds: 10),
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
          _ping = 'TIMEOUT';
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
    final direct = data['token'] ?? data['access_token'] ?? data['session_token'];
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
    return const {'true', '1', 'yes', 'enabled', 'active'}.contains(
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
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return fallback;
  }

  Future<Map<String, dynamic>> _request(String path) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 20);

    try {
      final request = await client
          .getUrl(Uri.parse('$panelUrl$path'))
          .timeout(const Duration(seconds: 20));

      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set('X-Device-Id', _deviceId);
      request.headers.set('X-Device-Name', 'Android device');
      request.headers.set('X-Device-Platform', Platform.operatingSystem);

      if (_token.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_token',
        );
      }

      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic> data;
      try {
        final decoded = jsonDecode(body);
        if (decoded is! Map) {
          throw const FormatException('Invalid panel response.');
        }
        data = _stringMap(decoded);
      } catch (_) {
        throw HttpException(
          'Panel returned an invalid response (HTTP ${response.statusCode}).',
        );
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw _SessionRejectedException(
          (data['message'] ??
                  data['error'] ??
                  data['code'] ??
                  'The panel could not verify this session.')
              .toString(),
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          (data['message'] ?? data['error'] ?? 'Panel request failed.')
              .toString(),
        );
      }

      return data;
    } on TimeoutException {
      throw TimeoutException(
        'The panel did not respond in time. Your saved account has been kept.',
      );
    } on SocketException {
      throw const SocketException(
        'The panel could not be reached. Check your internet connection.',
      );
    } finally {
      client.close(force: true);
    }
  }

  bool _supportedType(String type) {
    return const {'vless', 'vmess', 'trojan', 'shadowsocks'}
        .contains(type.toLowerCase());
  }

  Map<String, dynamic>? _findVpnOutbound(
    Map<String, dynamic> server,
    Map<String, dynamic> data,
  ) {
    final direct = server['outbound'];
    if (direct is Map) {
      final item = _stringMap(direct);
      final type = (item['type'] ?? '').toString().toLowerCase();
      if (_supportedType(type)) return item;
    }

    final candidates = <dynamic>[
      server['outbounds'],
      data['outbounds'],
      if (data['config'] is Map) (data['config'] as Map)['outbounds'],
    ];

    for (final candidate in candidates) {
      if (candidate is! List) continue;
      for (final item in candidate) {
        if (item is! Map) continue;
        final type = (item['type'] ?? '').toString().toLowerCase();
        if (_supportedType(type)) return _stringMap(item);
      }
    }

    final type = (server['type'] ?? '').toString().toLowerCase();
    if (_supportedType(type)) return server;

    final oldConfig = data['config'];
    if (oldConfig is Map) {
      final oldType = (oldConfig['type'] ?? '').toString().toLowerCase();
      if (_supportedType(oldType)) return _stringMap(oldConfig);
    }

    return null;
  }

  String _locationFor(
    Map<String, dynamic> session,
    Map<String, dynamic> config,
  ) {
    final servers = session['servers'];
    if (servers is List && servers.isNotEmpty) {
      final selected = servers.first;
      if (selected is Map) {
        final location = _firstString(selected, [
          'location',
          'city',
          'region',
          'name',
          'server_name',
        ]);
        if (location.isNotEmpty) return location;
      }
    }

    final location = _firstString(
      config,
      ['location', 'city', 'region', 'server_name'],
    );
    return location.isEmpty ? 'Cape Town ZA' : location;
  }

  Map<String, dynamic>? _normalizeSession(Map<String, dynamic> data) {
    dynamic rawProfile = data['profile'];

    if (rawProfile is! Map) {
      rawProfile = {
        'status': data['status'] ?? '',
        'can_connect': data['can_connect'] ?? false,
        'custom_message': data['custom_message'] ?? '',
        'expires': data['expires'] ?? '',
        'quota_bytes': data['quota_bytes'] ?? 0,
        'traffic_used_bytes': data['traffic_used_bytes'] ?? 0,
      };
    }

    final profile = _stringMap(rawProfile);
    final status = (profile['status'] ?? data['status'] ?? '')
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
      if (first is Map) server = _stringMap(first);
    }

    if (server == null && data['config'] is Map) {
      server = _stringMap(data['config'] as Map);
    }

    if (server == null && data['outbounds'] is List) {
      server = data;
    }

    if (server == null) return null;

    final rawConfig = data['config'];
    final fullConfigCandidate = data['singbox_config'] ??
        data['full_config'] ??
        (rawConfig is Map && rawConfig.containsKey('inbounds')
            ? rawConfig
            : null);

    Map<String, dynamic>? fullConfig;
    if (fullConfigCandidate is Map &&
        fullConfigCandidate['inbounds'] is List &&
        fullConfigCandidate['outbounds'] is List) {
      fullConfig = _stringMap(fullConfigCandidate);
    }

    final outbound = _findVpnOutbound(server, data);
    if (outbound == null && fullConfig == null) return null;

    final rawOutbounds = server['outbounds'] ??
        data['outbounds'] ??
        (rawConfig is Map ? rawConfig['outbounds'] : null);

    final suppliedOutbounds = <Map<String, dynamic>>[];
    if (rawOutbounds is List) {
      for (final item in rawOutbounds) {
        if (item is Map) suppliedOutbounds.add(_stringMap(item));
      }
    }

    if (outbound != null) {
      final outboundTag = (outbound['tag'] ?? 'primenet').toString();
      final exists = suppliedOutbounds.any(
        (item) => (item['tag'] ?? '').toString() == outboundTag,
      );
      if (!exists) suppliedOutbounds.add(outbound);
    }

    final mainTag = (outbound?['tag'] ?? 'primenet').toString();
    final serverAddress = _firstString(
      server,
      ['server', 'address', 'server_address'],
      (outbound?['server'] ?? '').toString(),
    );

    final serverPort = server['server_port'] ??
        server['port'] ??
        outbound?['server_port'] ??
        '';

    final protocol = _firstString(
      server,
      ['protocol'],
      (outbound?['type'] ?? '').toString(),
    );

    final config = <String, dynamic>{
      'server': serverAddress,
      'port': serverPort,
      'protocol': protocol,
      'outbound': outbound,
      'outbounds': suppliedOutbounds,
      'tag': mainTag,
      'can_connect': canConnect,
      'location': _locationFor(data, server),
      if (fullConfig != null) 'full_config': fullConfig,
    };

    return {
      ...data,
      'profile': profile,
      'servers': data['servers'] is List ? data['servers'] : [server],
      'config': config,
      'status': status,
      'can_connect': canConnect,
      'custom_message': profile['custom_message'] ?? profile['note'] ?? '',
    };
  }

  Future<void> _saveCachedSession(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cachedSessionKey, jsonEncode(data));
    if (_token.isNotEmpty) {
      await prefs.setString(_cachedTokenKey, _token);
    }
  }

  Future<void> _applySession(Map<String, dynamic> normalized) async {
    final rawConfig = normalized['config'];
    if (rawConfig is! Map) {
      throw Exception('The panel returned an invalid VPN configuration.');
    }

    final config = _stringMap(rawConfig);
    final prefs = await SharedPreferences.getInstance();
    final message = (normalized['custom_message'] ?? '').toString();
    final read = prefs.getBool('primenet_message_read') ?? false;

    if (!mounted) return;
    setState(() {
      _account = normalized;
      _config = config;
      _customMessage = message;
      _hasUnreadMessage = message.isNotEmpty && !read;
      _loading = false;
      _sessionRejected = false;
      _serverLocation = _locationFor(normalized, config);
    });
  }

  bool _hasUsableCachedSession() {
    if (_sessionRejected || _config.isEmpty || _account.isEmpty) return false;
    final profile = _account['profile'];
    if (profile is! Map) return false;

    final status = (profile['status'] ?? '').toString().toLowerCase();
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

  Future<void> _refreshSession({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;

    try {
      await _loadCredentials();

      if (_deviceId.isEmpty || _token.isEmpty) {
        if (mounted) setState(() => _loading = false);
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
          ? (profile['status'] ?? '').toString().toLowerCase()
          : '';

      if (normalized['can_connect'] != true ||
          !_isActiveStatus(status) ||
          _isBlockedStatus(status)) {
        if (SingBox.instance.isConnected) {
          try {
            await SingBox.instance.disconnect();
          } catch (e) {
            debugPrint('PrimeNet forced disconnect error: $e');
          }
        }

        _resetConnection();
        await _clearRejectedCache();

        if (!silent) _showError('Your PrimeNet account is not active.');
        return;
      }

      await _saveCachedSession(normalized);
      await _applySession(normalized);
    } on _SessionRejectedException catch (e) {
      if (SingBox.instance.isConnected) {
        try {
          await SingBox.instance.disconnect();
        } catch (_) {}
      }

      _resetConnection();
      await _clearRejectedCache();
      if (!silent) _showError('Panel session check failed: ${e.message}');
    } catch (e) {
      if (!_hasUsableCachedSession() && mounted) {
        setState(() => _loading = false);
        if (!silent) _showError('Unable to load account: $e');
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
  ]) {
    return (data[key] ?? fallback).toString().trim();
  }

  List<Map<String, dynamic>> _preparePanelOutbounds(
    Map<String, dynamic> config,
  ) {
    final main = config['outbound'];
    if (main is! Map) {
      throw Exception('The panel did not provide a VPN outbound.');
    }

    final mainOutbound = _stringMap(main);
    final mainType = (mainOutbound['type'] ?? '').toString().toLowerCase();

    if (!_supportedType(mainType)) {
      throw Exception('Unsupported panel VPN protocol: $mainType');
    }

    final server = (mainOutbound['server'] ?? '').toString().trim();
    final port = int.tryParse((mainOutbound['server_port'] ?? '').toString());

    if (server.isEmpty) {
      throw Exception('Panel VPN server address is missing.');
    }
    if (port == null || port < 1 || port > 65535) {
      throw Exception('Panel VPN server port is invalid.');
    }

    if (mainType == 'vless' || mainType == 'vmess') {
      final uuid = (mainOutbound['uuid'] ??
              mainOutbound['id'] ??
              mainOutbound['password'] ??
              '')
          .toString()
          .trim();

      if (uuid.isEmpty) {
        throw Exception('Panel returned missing $mainType credentials.');
      }
      mainOutbound['uuid'] = uuid;
    }

    if (mainType == 'trojan') {
      final password = (mainOutbound['password'] ??
              mainOutbound['uuid'] ??
              mainOutbound['secret'] ??
              '')
          .toString();

      if (password.isEmpty) {
        throw Exception('Panel returned missing Trojan credentials.');
      }
      mainOutbound['password'] = password;
    }

    if (mainType == 'shadowsocks') {
      final method = (mainOutbound['method'] ?? '').toString();
      final password =
          (mainOutbound['password'] ?? mainOutbound['secret'] ?? '').toString();

      if (method.isEmpty || password.isEmpty) {
        throw Exception('Panel returned incomplete Shadowsocks credentials.');
      }
      mainOutbound['password'] = password;
    }

    if ((mainOutbound['tag'] ?? '').toString().trim().isEmpty) {
      mainOutbound['tag'] = 'primenet';
    }

    final mainTag = mainOutbound['tag'].toString();
    final result = <Map<String, dynamic>>[];
    final seenTags = <String>{};
    final raw = config['outbounds'];

    if (raw is List) {
      var index = 0;
      for (final item in raw) {
        index++;
        if (item is! Map) continue;

        final outbound = _stringMap(item);
        final type = (outbound['type'] ?? '').toString().toLowerCase();

        if (type.isEmpty || type == 'direct' || type == 'block') continue;

        var tag = (outbound['tag'] ?? '').toString().trim();
        if (tag.isEmpty) {
          tag = type == 'http' || type == 'socks'
              ? 'prime-proxy-$index'
              : 'prime-outbound-$index';
          outbound['tag'] = tag;
        }

        if (tag == mainTag || !seenTags.add(tag)) continue;
        result.add(outbound);
      }
    }

    result.add(mainOutbound);

    final availableTags =
        result.map((item) => (item['tag'] ?? '').toString()).toSet();

    final detour = (mainOutbound['detour'] ?? '').toString().trim();
    if (detour.isNotEmpty && !availableTags.contains(detour)) {
      throw Exception(
        'The panel requires proxy "$detour", but did not provide its outbound.',
      );
    }

    return result;
  }

  Future<void> _connect() async {
    if (_connecting || _disconnecting) return;

    if (_connected || SingBox.instance.isConnected) {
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
      _connectionStartedAt = DateTime.now();
      _connectionTime = '00:00:00';
      _download = '0 B';
      _upload = '0 B';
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

      final status = (profile['status'] ?? '').toString().toLowerCase();
      final canConnect =
          session['can_connect'] == true || _asBool(profile['can_connect']);

      if (!canConnect || !_isActiveStatus(status) || _isBlockedStatus(status)) {
        throw Exception('Your account is not active according to the panel.');
      }

      final rawLatestConfig = session['config'];
      if (rawLatestConfig is! Map) {
        throw Exception('The panel VPN configuration is invalid.');
      }

      final latestConfig = _stringMap(rawLatestConfig);
      _usageSessionId = _newUsageSessionId();
      _pendingUploadTotal = 0;
      _pendingDownloadTotal = 0;
      _usageReportQueued = false;
      _usageReportTimer?.cancel();

      final fullConfig = latestConfig['full_config'];

      if (fullConfig is Map) {
        final fullConfigJson = jsonEncode(fullConfig);
        await SingBox.instance.checkConfig(fullConfigJson);
        await SingBox.instance.connect(
          fullConfigJson,
          applyRules: false,
          timeout: const Duration(seconds: 60),
        );
      } else {
        final outbounds = _preparePanelOutbounds(latestConfig);
        final rawMainOutbound = latestConfig['outbound'];

        if (rawMainOutbound is! Map) {
          throw Exception('The panel VPN outbound is invalid.');
        }

        final mainOutbound = _stringMap(rawMainOutbound);
        final mainTag = (mainOutbound['tag'] ?? 'primenet').toString();

        await SingBox.instance.connect(
          jsonEncode(outbounds),
          selectedTag: mainTag,
          timeout: const Duration(seconds: 60),
        );
      }

      if (!mounted) return;

      if (!SingBox.instance.isConnected) {
        throw Exception('The sing-box tunnel did not reach connected state.');
      }

      setState(() {
        _config = latestConfig;
        _account = session;
        _serverLocation = _locationFor(session, latestConfig);
        _connected = true;
        _connecting = false;
        _connectionStartedAt = DateTime.now();
      });

      await _readCurrentStats();
      _schedulePing();
    } on _SessionRejectedException catch (e) {
      _resetConnection();
      _showError(e.message);
    } catch (e) {
      _resetConnection();
      _showError('Connection failed: $e');
    }
  }

  Future<Map<String, dynamic>> _getSessionForConnection() async {
    await _loadCredentials();

    if (_deviceId.isEmpty || _token.isEmpty) {
      if (_hasUsableCachedSession()) return _account;

      throw Exception(
        'Saved account credentials are missing. Check account activation in Settings.',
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
        throw Exception('The panel returned an invalid account profile.');
      }

      final status = (profile['status'] ?? '').toString().toLowerCase();

      if (normalized['can_connect'] != true ||
          !_isActiveStatus(status) ||
          _isBlockedStatus(status)) {
        await _clearRejectedCache();
        throw _SessionRejectedException(
          'The panel reports that this account is not currently allowed to connect.',
        );
      }

      await _saveCachedSession(normalized);
      await _applySession(normalized);
      return normalized;
    } on _SessionRejectedException {
      await _clearRejectedCache();
      rethrow;
    } catch (_) {
      if (_hasUsableCachedSession()) return _account;
      rethrow;
    }
  }

  Future<void> _disconnect() async {
    if (_disconnecting) return;
    _disconnecting = true;

    _pingTimer?.cancel();
    _usageReportTimer?.cancel();

    try {
      if (SingBox.instance.isConnected) {
        try {
          final stats = await SingBox.instance.getConnectionStats(
            timeout: const Duration(seconds: 3),
          );
          _pendingUploadTotal = _totalBytes(stats.uploadTotal);
          _pendingDownloadTotal = _totalBytes(stats.downloadTotal);
        } catch (e) {
          debugPrint('PrimeNet final stats read error: $e');
        }

        if (_usageSessionId.isNotEmpty) {
          await _sendUsageTotals(force: true);
          final activeReport = _usageReportCompleter;
          if (activeReport != null) {
            try {
              await activeReport.future.timeout(const Duration(seconds: 20));
            } catch (_) {}
          }
        }
      }

      try {
        await SingBox.instance.disconnect();
      } catch (e) {
        _showError('Disconnect error: $e');
      }

      _resetConnection();
    } finally {
      _disconnecting = false;
    }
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
          style: const TextStyle(color: muted, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CLOSE', style: TextStyle(color: cyan)),
          ),
        ],
      ),
    );
  }

  Widget _connectionButton(double size) {
    final ringColor = _connected ? green : (_connecting ? orange : blue);
    final stateColor = ringColor;

    return GestureDetector(
      onTap: _connecting || _disconnecting ? null : _connect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF071B42),
          border: Border.all(color: ringColor, width: 5),
          boxShadow: [
            BoxShadow(
              color: ringColor.withValues(alpha: 0.27),
              blurRadius: 42,
              spreadRadius: 8,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.workspace_premium_rounded,
              size: size * 0.19,
              color: stateColor,
            ),
            Text(
              'P',
              style: TextStyle(
                color: stateColor,
                fontSize: size * 0.43,
                height: 0.9,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _connectionTime,
              style: TextStyle(
                color: stateColor,
                fontSize: size * 0.075,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _connectionStatus() {
    final color = _connected ? green : (_connecting ? orange : blue);
    final text = _connected
        ? 'CONNECTED'
        : (_connecting ? 'CONNECTING ...' : 'DISCONNECTED');

    return Column(
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color,
            fontSize: 17,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        if (_connecting) ...[
          const SizedBox(height: 7),
          const Text(
            'Please wait',
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ],
    );
  }

  Widget _serverCard() {
    final protocol = _value(_config, 'protocol', 'vmess').toLowerCase();

    return Expanded(
      child: Container(
        height: 112,
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 15),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: blue.withValues(alpha: 0.27)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Server',
              style: TextStyle(
                color: Color(0xFF8795D8),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _serverLocation,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: blue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: blue.withValues(alpha: 0.25)),
              ),
              child: Text(
                protocol.isEmpty ? 'vmess' : protocol,
                style: const TextStyle(
                  color: blue,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pingCard() {
    final stateText = _connected
        ? 'BEST LOCKED'
        : (_connecting ? 'ESTABLISHING' : 'NOT CONNECTED');
    final stateColor = _connected ? green : (_connecting ? orange : blue);

    return Expanded(
      child: Container(
        height: 112,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1E43),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: blue.withValues(alpha: 0.27)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'PING',
              style: TextStyle(
                color: Color(0xFF8795D8),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _ping,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              stateText,
              style: TextStyle(
                color: stateColor,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _speedPanel() {
    final statusColor = _connected ? green : (_connecting ? orange : blue);
    final statusText =
        _connected ? 'TUNNEL LOCKED' : (_connecting ? 'CONNECTING' : 'TUNNEL OFFLINE');

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B1E43),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: blue.withValues(alpha: 0.27)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 14, 17, 13),
            child: Row(
              children: [
                const Text(
                  'LIVE USAGE',
                  style: TextStyle(
                    color: Color(0xFF8795D8),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.55),
                    ),
                    color: statusColor.withValues(alpha: 0.06),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: blue.withValues(alpha: 0.2)),
          SizedBox(
            height: 98,
            child: Row(
              children: [
                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_downward_rounded,
                    label: 'DOWNLOAD',
                    value: _connected ? _download : '0.0 KB',
                    color: cyan,
                  ),
                ),
                Container(
                  width: 1,
                  height: 98,
                  color: blue.withValues(alpha: 0.2),
                ),
                Expanded(
                  child: _speedItem(
                    icon: Icons.arrow_upward_rounded,
                    label: 'UPLOAD',
                    value: _connected ? _upload : '0.0 KB',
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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 29),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF8795D8),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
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

  Widget _bottomNavigation() {
    return Container(
      height: 82,
      decoration: const BoxDecoration(
        color: Color(0xFF0D1D38),
        border: Border(
          top: BorderSide(color: Color(0x332D70D9), width: 1),
        ),
      ),
      child: Row(
        children: [
          _navigationItem(Icons.home_rounded, 'Home', true, () {}),
          _navigationItem(
            Icons.bar_chart_rounded,
            'Usage',
            false,
            () => Navigator.pushNamed(context, '/usage'),
          ),
          _navigationItem(
            Icons.settings_rounded,
            'Settings',
            false,
            () => Navigator.pushNamed(context, '/settings'),
          ),
          _navigationItem(
            Icons.menu_book_rounded,
            'Guide',
            false,
            () => Navigator.pushNamed(context, '/guide'),
          ),
        ],
      ),
    );
  }

  Widget _navigationItem(
    IconData icon,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 78,
              height: 39,
              decoration: BoxDecoration(
                color: selected ? cyan : Colors.transparent,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Icon(
                icon,
                color: selected ? navy : Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white,
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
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
            final circleSize = (height * 0.265).clamp(180.0, 235.0);

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Column(
                children: [
                  SizedBox(
                    height: 58,
                    child: Row(
                      children: [
                        const Spacer(),
                        const Text(
                          'PRIME NET ',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Text(
                          'VPN',
                          style: TextStyle(
                            color: _connecting ? orange : blue,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 55,
                          height: 55,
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
                                  size: 26,
                                ),
                                if (_hasUnreadMessage)
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 9,
                                      height: 9,
                                      decoration: const BoxDecoration(
                                        color: cyan,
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
                  SizedBox(height: height * 0.075),
                  Center(child: _connectionButton(circleSize.toDouble())),
                  SizedBox(height: height * 0.025),
                  _connectionStatus(),
                  const Spacer(),
                  Row(
                    children: [
                      _serverCard(),
                      const SizedBox(width: 14),
                      _pingCard(),
                    ],
                  ),
                  SizedBox(height: height * 0.085),
                  _speedPanel(),
                  const Spacer(),
                  const Text(
                    'CREATED BY - NELISEKA AND R.MUKHETHWA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF8795D8),
                      fontSize: 10,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: _bottomNavigation(),
    );
  }
}

class _SessionRejectedException implements Exception {
  final String message;

  const _SessionRejectedException(this.message);

  @override
  String toString() => message;
}
