import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color usageNavy = Color(0xFF071224);
const Color usagePanel = Color(0xFF101F36);
const Color usageBlue = Color(0xFF168CFF);
const Color usageCyan = Color(0xFF00C8FF);
const Color usageMuted = Color(0xFF8FA5C2);

class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  static const String baseUrl = 'https://primenet-vpn.onrender.com';

  static const String _cacheKey = 'primenet_cached_usage_profile';
  static const String _cacheDeviceKey = 'primenet_cached_usage_device';

  static const Duration _refreshInterval = Duration(seconds: 15);

  Map<String, dynamic>? account;

  bool loading = true;
  bool activating = false;
  bool _refreshing = false;

  String? errorMessage;

  Timer? refreshTimer;
  Timer? graphTimer;

  int downloadRate = 0;
  int uploadRate = 0;
  int downloadTotal = 0;
  int uploadTotal = 0;
  int peakRate = 0;

  final List<double> _graphPoints = List<double>.filled(45, 0);

  @override
  void initState() {
    super.initState();

    _loadCachedUsage();
    refreshUsage();

    refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => refreshUsage(showLoader: false),
    );

    graphTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (!mounted) return;

        setState(() {
          final speed = (downloadRate + uploadRate).toDouble();
          _graphPoints.removeAt(0);
          _graphPoints.add(speed);

          if (speed > peakRate) {
            peakRate = speed.round();
          }
        });
      },
    );
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    graphTimer?.cancel();
    super.dispose();
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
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
    }.contains(value?.toString().trim().toLowerCase() ?? '');
  }

  String? _findToken(dynamic value) {
    if (value is! Map) return null;

    for (final key in ['token', 'access_token', 'session_token']) {
      final token = value[key]?.toString().trim();
      if (token != null && token.isNotEmpty) return token;
    }

    for (final key in [
      'data',
      'account',
      'user',
      'client',
      'session',
      'result',
      'activation',
    ]) {
      final token = _findToken(value[key]);
      if (token != null) return token;
    }

    return null;
  }

  Future<String?> _loadToken(SharedPreferences prefs) async {
    for (final key in ['primenet_session_token', 'primenet_token']) {
      final token = prefs.getString(key)?.trim();
      if (token != null && token.isNotEmpty) return token;
    }

    final saved = prefs.getString('primenet_trial_activation');

    if (saved != null && saved.isNotEmpty) {
      try {
        final token = _findToken(jsonDecode(saved));

        if (token != null && token.isNotEmpty) {
          await prefs.setString('primenet_session_token', token);
          return token;
        }
      } catch (_) {}
    }

    return null;
  }

  Future<void> _loadCachedUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty || prefs.getString(_cacheDeviceKey) != id) {
        return;
      }

      final saved = prefs.getString(_cacheKey);
      if (saved == null || saved.isEmpty) return;

      final profile = _asMap(jsonDecode(saved));
      if (profile == null || !mounted || account != null) return;

      setState(() {
        account = profile;
        loading = false;
      });

      _readTrafficValues(profile);
    } catch (_) {}
  }

  Future<void> _saveCache(
    SharedPreferences prefs,
    Map<String, dynamic> profile,
    String deviceId,
  ) async {
    await prefs.setString(_cacheKey, jsonEncode(profile));
    await prefs.setString(_cacheDeviceKey, deviceId);
  }

  Future<void> _clearCache(SharedPreferences prefs) async {
    await prefs.remove(_cacheKey);
    await prefs.remove(_cacheDeviceKey);
  }

  Future<Map<String, dynamic>> _getSession(
    String deviceId,
    String token,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..idleTimeout = const Duration(seconds: 10);

    try {
      final request = await client
          .getUrl(Uri.parse('$baseUrl/api/client/session'))
          .timeout(const Duration(seconds: 10));

      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set('X-Device-Id', deviceId)
        ..set('X-Device-Name', 'Android device')
        ..set('X-Device-Platform', 'Android');

      final response = await request
          .close()
          .timeout(const Duration(seconds: 10));

      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 401 || response.statusCode == 403) {
        String message = 'Your PrimeNet session was rejected.';

        try {
          final decoded = jsonDecode(body);
          if (decoded is Map) {
            message = (
              decoded['message'] ??
              decoded['error'] ??
              message
            ).toString();
          }
        } catch (_) {}

        throw _UsageSessionRejected(message);
      }

      dynamic decoded;

      try {
        decoded = jsonDecode(body);
      } catch (_) {
        throw HttpException('Invalid response from PrimeNet server.');
      }

      if (decoded is! Map) {
        throw HttpException('Invalid response from PrimeNet server.');
      }

      final result = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        final message = result['message']?.toString() ??
            result['error']?.toString() ??
            'Request failed (HTTP ${response.statusCode}).';

        throw HttpException(message);
      }

      return result;
    } on TimeoutException {
      throw TimeoutException('PrimeNet server did not respond in time.');
    } on SocketException {
      throw const SocketException(
        'Could not reach the PrimeNet server. Check your internet connection.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic>? _extractProfile(Map<String, dynamic> result) {
    Map<String, dynamic>? profile;

    final direct = _asMap(result['profile']);
    if (direct != null) profile = direct;

    final data = _asMap(result['data']);

    if (profile == null && data != null) {
      profile = _asMap(data['profile']);

      if (profile == null &&
          (data.containsKey('traffic_used_bytes') ||
              data.containsKey('quota_bytes'))) {
        profile = data;
      }
    }

    if (profile == null) {
      for (final key in ['account', 'user', 'client']) {
        final nested = _asMap(result[key]);
        if (nested != null) {
          profile = nested;
          break;
        }
      }
    }

    profile ??= (
      result.containsKey('traffic_used_bytes') ||
              result.containsKey('quota_bytes')
          ? result
          : null
    );

    if (profile == null) return null;

    final merged = Map<String, dynamic>.from(profile);

    final sources = <Map<String, dynamic>>[
      result,
      if (data != null) data,
      if (data != null && data['usage'] is Map)
        Map<String, dynamic>.from(data['usage'] as Map),
      if (result['usage'] is Map)
        Map<String, dynamic>.from(result['usage'] as Map),
    ];

    const keys = [
      'traffic_used_bytes',
      'used_bytes',
      'upload_download_bytes',
      'total_used',
      'traffic_used',
      'used',
      'quota_bytes',
      'traffic_limit_bytes',
      'limit_bytes',
      'total_quota',
      'traffic_limit',
      'unlimited',
      'expires',
      'expiry',
      'expiry_date',
      'expire_at',
      'expires_at',
      'status',
      'can_connect',
      'download_speed',
      'download_rate',
      'download_bps',
      'upload_speed',
      'upload_rate',
      'upload_bps',
      'download_total_bytes',
      'upload_total_bytes',
      'today_used_bytes',
      'daily_used_bytes',
      'weekly_used_bytes',
      'monthly_used_bytes',
      'yearly_used_bytes',
      'today_upload_bytes',
      'today_download_bytes',
      'weekly_upload_bytes',
      'weekly_download_bytes',
      'monthly_upload_bytes',
      'monthly_download_bytes',
      'yearly_upload_bytes',
      'yearly_download_bytes',
    ];

    for (final source in sources) {
      for (final key in keys) {
        if ((!merged.containsKey(key) || merged[key] == null) &&
            source.containsKey(key)) {
          merged[key] = source[key];
        }
      }
    }

    return merged;
  }

  bool _blocked(Map<String, dynamic> profile) {
    final status =
        profile['status']?.toString().trim().toLowerCase() ?? '';

    if (profile.containsKey('can_connect') &&
        !_asBool(profile['can_connect'])) {
      return true;
    }

    return status != 'active' && status != 'enabled';
  }

  Future<void> refreshUsage({bool showLoader = true}) async {
    if (_refreshing) return;

    _refreshing = true;

    if (showLoader && account == null && mounted) {
      setState(() {
        loading = true;
        errorMessage = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty) {
        throw Exception('Device ID not found. Open Settings first.');
      }

      final token = await _loadToken(prefs);

      if (token == null || token.isEmpty) {
        throw Exception(
          'No panel session found. Activate your account first.',
        );
      }

      final result = await _getSession(id, token);
      final profile = _extractProfile(result);

      if (profile == null) {
        throw Exception('The panel did not return account information.');
      }

      if (_blocked(profile)) {
        await _clearCache(prefs);

        if (!mounted) return;

        setState(() {
          account = profile;
          errorMessage =
              'This account is inactive, suspended, revoked, expired, or has reached its data limit.';
          loading = false;
        });

        _readTrafficValues(profile);
        return;
      }

      await _saveCache(prefs, profile, id);

      if (!mounted) return;

      setState(() {
        account = profile;
        errorMessage = null;
        loading = false;
      });

      _readTrafficValues(profile);
    } on _UsageSessionRejected catch (error) {
      final prefs = await SharedPreferences.getInstance();

      await _clearCache(prefs);
      await prefs.remove('primenet_session_token');
      await prefs.remove('primenet_token');
      await prefs.setBool('primenet_trial_activated', false);

      if (!mounted) return;

      setState(() {
        account = null;
        errorMessage = '${error.message} Activate your account again.';
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      final message =
          error.toString().replaceFirst('Exception: ', '');

      setState(() {
        errorMessage = message;
        loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  int _bytes(dynamic value) {
    if (value is num) {
      if (!value.isFinite || value < 0) return 0;
      return value.round();
    }

    if (value == null) return 0;

    final raw = value
        .toString()
        .trim()
        .toUpperCase()
        .replaceAll(',', '');

    final match = RegExp(r'^([\d.]+)\s*(B|KB|MB|GB|TB)?$')
        .firstMatch(raw);

    if (match == null) {
      final parsed = double.tryParse(raw);
      if (parsed == null || !parsed.isFinite || parsed < 0) {
        return 0;
      }
      return parsed.round();
    }

    final amount = double.tryParse(match.group(1)!) ?? 0;
    if (!amount.isFinite || amount < 0) return 0;

    const factors = <String, double>{
      'B': 1,
      'KB': 1024,
      'MB': 1048576,
      'GB': 1073741824,
      'TB': 1099511627776,
    };

    return (amount * (factors[match.group(2) ?? 'B'] ?? 1)).round();
  }

  String _formatBytes(int bytes) {
    if (bytes < 0) bytes = 0;
    if (bytes < 1024) return '$bytes B';

    const units = ['KB', 'MB', 'GB', 'TB', 'PB'];

    double amount = bytes.toDouble();
    var index = -1;

    while (amount >= 1024 && index < units.length - 1) {
      amount /= 1024;
      index++;
    }

    return '${amount.toStringAsFixed(amount >= 100 ? 0 : 1)} ${units[index]}';
  }

  String _formatRate(int bytes) => '${_formatBytes(bytes)}/s';

  dynamic _value(List<String> keys) {
    if (account == null) return null;

    for (final key in keys) {
      final value = account![key];

      if (value != null && value.toString().isNotEmpty) {
        return value;
      }
    }

    return null;
  }

  int _readInt(List<String> keys) => _bytes(_value(keys));

  void _readTrafficValues(Map<String, dynamic> profile) {
    final down = _bytes(
      profile['download_speed'] ??
          profile['download_rate'] ??
          profile['download_bps'],
    );

    final up = _bytes(
      profile['upload_speed'] ??
          profile['upload_rate'] ??
          profile['upload_bps'],
    );

    final downTotal = _bytes(
      profile['download_total_bytes'] ??
          profile['download_total'] ??
          profile['download_bytes'],
    );

    final upTotal = _bytes(
      profile['upload_total_bytes'] ??
          profile['upload_total'] ??
          profile['upload_bytes'],
    );

    if (!mounted) return;

    setState(() {
      downloadRate = down;
      uploadRate = up;

      if (downTotal > 0) downloadTotal = downTotal;
      if (upTotal > 0) uploadTotal = upTotal;

      peakRate = math.max(peakRate, down + up);
    });
  }

  String _expiry(dynamic value, {bool time = false}) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Not set';
    }

    DateTime? date;

    if (value is num) {
      final n = value.toInt();

      date = DateTime.fromMillisecondsSinceEpoch(
        n > 9999999999 ? n : n * 1000,
        isUtc: true,
      );
    } else {
      date = DateTime.tryParse(value.toString());
    }

    if (date == null) return 'Not set';

    final local = date.toLocal();

    if (time) {
      return '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  void _message(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Colors.red.shade900 : usagePanel,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _activate(String code) async {
    final clean = code.trim().toUpperCase();

    if (clean.isEmpty || !clean.startsWith('PRIME-')) {
      _message('Enter a valid PRIME- trial code.', error: true);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      _message('Device ID not found. Open Settings first.', error: true);
      return;
    }

    if (!mounted) return;
    setState(() => activating = true);

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);

    try {
      final request = await client
          .postUrl(
            Uri.parse('$baseUrl/api/client/trial/activate'),
          )
          .timeout(const Duration(seconds: 12));

      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set('X-Device-Id', id)
        ..set('X-Device-Name', 'Android device')
        ..set('X-Device-Platform', 'Android');

      request.write(
        jsonEncode({
          'trial_code': clean,
          'device_id': id,
        }),
      );

      final response = await request
          .close()
          .timeout(const Duration(seconds: 15));

      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));

      dynamic decoded;

      try {
        decoded = jsonDecode(body);
      } catch (_) {
        throw Exception(
          'Invalid activation response from PrimeNet server.',
        );
      }

      if (decoded is! Map ||
          response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] == false) {
        final message = decoded is Map
            ? (
                decoded['message'] ??
                decoded['error'] ??
                'Activation failed.'
              )
            : 'Activation failed.';

        throw Exception(message.toString());
      }

      final result = Map<String, dynamic>.from(decoded);
      final token = _findToken(result);

      if (token == null || token.isEmpty) {
        throw Exception(
          'The panel did not return a session token.',
        );
      }

      await prefs.setString('primenet_trial_code', clean);
      await prefs.setString(
        'primenet_trial_activation',
        jsonEncode(result),
      );
      await prefs.setString('primenet_session_token', token);
      await prefs.setBool('primenet_trial_activated', true);

      await _clearCache(prefs);

      if (!mounted) return;

      setState(() {
        account = null;
        errorMessage = null;
      });

      _message(result['message']?.toString() ?? 'Account activated.');
      await refreshUsage(showLoader: false);
    } on TimeoutException {
      _message('Activation request timed out. Try again.', error: true);
    } catch (e) {
      _message(
        e.toString().replaceFirst('Exception: ', ''),
        error: true,
      );
    } finally {
      client.close(force: true);

      if (mounted) {
        setState(() => activating = false);
      }
    }
  }

  void _showTrialDialog() {
    final controller = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: usagePanel,
        title: const Text(
          'Enter Trial Code',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'PRIME-XXXXXXXX',
            hintStyle: const TextStyle(color: usageMuted),
            filled: true,
            fillColor: usageNavy,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: BorderSide(
                color: usageBlue.withValues(alpha: .5),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(color: usageCyan),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: usageMuted),
            ),
          ),
          ElevatedButton(
            onPressed: activating
                ? null
                : () {
                    final code = controller.text;
                    Navigator.pop(dialogContext);
                    _activate(code);
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: usageBlue,
              foregroundColor: Colors.white,
            ),
            child: const Text('ACTIVATE'),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  Widget _trafficPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 17, 15, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF081936).withValues(alpha: .72),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: usageBlue.withValues(alpha: .35),
        ),
        boxShadow: [
          BoxShadow(
            color: usageBlue.withValues(alpha: .08),
            blurRadius: 22,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: usageCyan,
                  shape: BoxShape.circle,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: usageBlue.withValues(alpha: .65),
                  ),
                ),
                child: Text(
                  'Peak  ${_formatRate(peakRate)}',
                  style: const TextStyle(
                    color: usageBlue,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _speedCard(
                  title: 'DOWNLOAD',
                  icon: Icons.arrow_downward_rounded,
                  rate: downloadRate,
                  total: downloadTotal,
                  highlighted: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _speedCard(
                  title: 'UPLOAD',
                  icon: Icons.arrow_upward_rounded,
                  rate: uploadRate,
                  total: uploadTotal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          SizedBox(
            height: 125,
            width: double.infinity,
            child: CustomPaint(
              painter: _UsageGraphPainter(
                points: _graphPoints,
                lineColor: usageBlue,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                '-40s',
                style: TextStyle(color: usageMuted, fontSize: 12),
              ),
              Text(
                'LIVE',
                style: TextStyle(
                  color: usageBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _speedCard({
    required String title,
    required IconData icon,
    required int rate,
    required int total,
    bool highlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 9, 11),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1B3A),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: usageBlue.withValues(
            alpha: highlighted ? .75 : .32,
          ),
          width: highlighted ? 1.2 : 1,
        ),
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: usageBlue.withValues(alpha: .08),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: usageBlue, size: 19),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: usageMuted,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatRate(rate),
              style: const TextStyle(
                color: usageBlue,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatBytes(total),
              style: const TextStyle(
                color: usageMuted,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodCard({
    required String title,
    required int total,
    required int upload,
    required int download,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 12, 13),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1A37).withValues(alpha: .9),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: usageBlue.withValues(alpha: .23),
        ),
        boxShadow: [
          BoxShadow(
            color: usageBlue.withValues(alpha: .035),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: usageBlue,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: .4,
            ),
          ),
          const SizedBox(height: 9),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatBytes(total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '↑ ${_formatBytes(upload)}  ↓ ${_formatBytes(download)}',
              style: const TextStyle(
                color: usageMuted,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomNavigation() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF07142F),
        border: Border(
          top: BorderSide(
            color: usageBlue.withValues(alpha: .28),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          _navItem(Icons.home_outlined, 'Home', false),
          _navItem(Icons.bar_chart_rounded, 'Usage', true),
          _navItem(Icons.settings_outlined, 'Settings', false),
          _navItem(Icons.menu_book_outlined, 'Guide', false),
        ],
      ),
    );
  }

  Widget _navItem(IconData icon, String label, bool selected) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 39,
            width: 78,
            decoration: BoxDecoration(
              color: selected ? usageBlue : Colors.transparent,
              borderRadius: BorderRadius.circular(25),
            ),
            child: Icon(
              icon,
              color: selected ? Colors.white : usageBlue.withValues(alpha: .8),
              size: 26,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : usageBlue.withValues(alpha: .8),
              fontSize: 12,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = _readInt([
      'today_used_bytes',
      'daily_used_bytes',
      'today_total_bytes',
    ]);

    final weekly = _readInt([
      'weekly_used_bytes',
      'week_used_bytes',
      'weekly_total_bytes',
    ]);

    final monthly = _readInt([
      'monthly_used_bytes',
      'month_used_bytes',
      'monthly_total_bytes',
    ]);

    final yearly = _readInt([
      'yearly_used_bytes',
      'year_used_bytes',
      'yearly_total_bytes',
    ]);

    final todayUpload = _readInt([
      'today_upload_bytes',
      'daily_upload_bytes',
    ]);

    final todayDownload = _readInt([
      'today_download_bytes',
      'daily_download_bytes',
    ]);

    final weeklyUpload = _readInt(['weekly_upload_bytes']);
    final weeklyDownload = _readInt(['weekly_download_bytes']);
    final monthlyUpload = _readInt(['monthly_upload_bytes']);
    final monthlyDownload = _readInt(['monthly_download_bytes']);
    final yearlyUpload = _readInt(['yearly_upload_bytes']);
    final yearlyDownload = _readInt(['yearly_download_bytes']);

    return Scaffold(
      backgroundColor: usageNavy,
      bottomNavigationBar: _bottomNavigation(),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: usageCyan,
          backgroundColor: usagePanel,
          onRefresh: () => refreshUsage(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Usages',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 37,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _refreshing
                        ? null
                        : () => refreshUsage(),
                    tooltip: 'Refresh usage',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: usageCyan,
                      size: 25,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 48),
              _trafficPanel(),
              const SizedBox(height: 17),
              Row(
                children: [
                  Expanded(
                    child: _periodCard(
                      title: 'TODAY',
                      total: today,
                      upload: todayUpload,
                      download: todayDownload,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _periodCard(
                      title: 'WEEKLY',
                      total: weekly,
                      upload: weeklyUpload,
                      download: weeklyDownload,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _periodCard(
                      title: 'MONTHLY',
                      total: monthly,
                      upload: monthlyUpload,
                      download: monthlyDownload,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _periodCard(
                      title: 'YEARLY',
                      total: yearly,
                      upload: yearlyUpload,
                      download: yearlyDownload,
                    ),
                  ),
                ],
              ),
              if (!loading && errorMessage != null) ...[
                const SizedBox(height: 17),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: usagePanel,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: usageBlue.withValues(alpha: .25),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: usageMuted,
                      ),
                      const SizedBox(height: 7),
                      const Text(
                        'Usage unavailable',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: usageMuted,
                          fontSize: 12,
                        ),
                      ),
                      TextButton(
                        onPressed: () => refreshUsage(),
                        child: const Text(
                          'TRY AGAIN',
                          style: TextStyle(color: usageCyan),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (account == null && !loading) ...[
                const SizedBox(height: 17),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: usagePanel,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: usageBlue.withValues(alpha: .22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.vpn_key_rounded,
                            color: usageCyan,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Activate your account',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Enter the trial code provided by your seller to activate this device.',
                        style: TextStyle(
                          color: usageMuted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed:
                              activating ? null : _showTrialDialog,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: usageCyan,
                            side: BorderSide(
                              color: usageCyan.withValues(alpha: .6),
                            ),
                          ),
                          child: activating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: usageCyan,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('ENTER TRIAL CODE'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UsageGraphPainter extends CustomPainter {
  final List<double> points;
  final Color lineColor;

  const _UsageGraphPainter({
    required this.points,
    required this.lineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()
      ..color = const Color(0xFF030D25)
      ..style = PaintingStyle.fill;

    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(13),
    );

    canvas.drawRRect(rect, background);

    final gridPaint = Paint()
      ..color = const Color(0xFF18345D).withValues(alpha: .65)
      ..strokeWidth = 0.8;

    for (int i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      double x = 0;

      while (x < size.width) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 5, size.width), y),
          gridPaint,
        );
        x += 10;
      }
    }

    if (points.isEmpty) return;

    final maxValue = math.max(
      1.0,
      points.reduce(math.max),
    );

    final path = Path();

    for (int i = 0; i < points.length; i++) {
      final x = points.length <= 1
          ? 0.0
          : size.width * i / (points.length - 1);

      final normalized = points[i] / maxValue;
      final y = size.height - 5 -
          (normalized * size.height * .22);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final glow = Paint()
      ..color = lineColor.withValues(alpha: .18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final line = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, glow);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _UsageGraphPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.lineColor != lineColor;
  }
}

class _UsageSessionRejected implements Exception {
  final String message;

  const _UsageSessionRejected(this.message);

  @override
  String toString() => message;
}
