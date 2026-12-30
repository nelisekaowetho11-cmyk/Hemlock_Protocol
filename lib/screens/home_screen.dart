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
  bool _disconnectingForRejection = false;

  String _deviceId = '';
  String _token = '';
  String _download = '0 B';
  String _upload = '0 B';
  String _connectionTime = '00:00:00';
  String _ping = '-- ms';
  String _customMessage = '';
  String _serverLocation = 'PRIME SERVER';
  String _usageSessionId = '';

  int _pendingUploadTotal = 0;
  int _pendingDownloadTotal = 0;
  int _connectionAttempt = 0;

  Completer<void>? _usageReportCompleter;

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
      const Duration(seconds: 2),
      (_) {
        if (!_loading || _deviceId.isNotEmpty) {
          unawaited(_refreshSession(silent: true));
        }
      },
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
          (profile['custom_message'] ?? profile['note'] ?? '')
              .toString();

      final read =
          prefs.getBool('primenet_message_read') ?? false;

      if (!mounted) return;

      setState(() {
        _account = normalized;
        _config = Map<String, dynamic>.from(config);
        _customMessage = message;
        _hasUnreadMessage = message.isNotEmpty && !read;
        _serverLocation = _locationFor(normalized, config);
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
          if (_sessionRejected) {
            unawaited(_disconnectForRejectedSession());
            return;
          }

          if (_usageSessionId.isEmpty) {
            _usageSessionId = _newUsageSessionId();
          }

          setState(() {
            _connected = true;
            _connecting = false;
            _connectionStartedAt ??= DateTime.now();
          });

          unawaited(_readCurrentStats());
          _schedulePing();
        } else if (name == 'connecting') {
          if (_sessionRejected) {
            unawaited(_disconnectForRejectedSession());
            return;
          }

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
        if (!mounted) return;

        if (!_sessionRejected &&
            (SingBox.instance.isConnected || _connected)) {
          _applyTrafficStats(stats);
        }
      },
      onError: (e) {
        debugPrint('PrimeNet statistics error: $e');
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
        _sessionRejected ||
        !SingBox.instance.isConnected) {
      return;
    }

    _statsRequestRunning = true;

    try {
      final stats = await SingBox.instance.getConnectionStats(
        timeout: const Duration(seconds: 3),
      );

      if (!mounted ||
          _sessionRejected ||
          !SingBox.instance.isConnected) {
        return;
      }

      _applyTrafficStats(stats);
    } catch (e) {
      debugPrint('PrimeNet initial stats error: $e');
    } finally {
      _statsRequestRunning = false;
    }
  }

  void _applyTrafficStats(dynamic stats) {
    if (!mounted || stats == null || _sessionRejected) return;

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

      if (_download == download &&
          _upload == upload &&
          _connected) {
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
    if (_sessionRejected ||
        (_usageReportTimer?.isActive ?? false)) {
      return;
    }

    _usageReportTimer = Timer(
      const Duration(seconds: 10),
      () {
        _usageReportTimer = null;
        unawaited(_sendUsageTotals());
      },
    );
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

    if (decimal == null ||
        !decimal.isFinite ||
        decimal < 0) {
      return 0;
    }

    return decimal.toInt();
  }
