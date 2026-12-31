import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color usageNavy = Color(0xFF071224);
const Color usagePanel = Color(0xFF101F36);
const Color usageBlue = Color(0xFF168CFF);
const Color usageCyan = Color(0xFF00C8FF);
const Color usageGold = Color(0xFFD3AB4B);
const Color usageMuted = Color(0xFF8FA5C2);

class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  static const String baseUrl =
      'https://primenet-vpn.onrender.com';

  static const String _cacheKey =
      'primenet_cached_usage_profile';

  static const String _cacheDeviceKey =
      'primenet_cached_usage_device';

  static const Duration _refreshInterval =
      Duration(seconds: 15);

  Map<String, dynamic>? account;

  bool loading = true;
  bool activating = false;
  bool _refreshing = false;

  String? errorMessage;

  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();

    _loadCachedUsage();
    refreshUsage();

    refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => refreshUsage(showLoader: false),
    );
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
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
    }.contains(
      value?.toString().trim().toLowerCase() ?? '',
    );
  }

  String? _findToken(dynamic value) {
    if (value is! Map) return null;

    for (final key in [
      'token',
      'access_token',
      'session_token',
    ]) {
      final token = value[key]?.toString().trim();

      if (token != null && token.isNotEmpty) {
        return token;
      }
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

  Future<String?> _loadToken(
    SharedPreferences prefs,
  ) async {
    for (final key in [
      'primenet_session_token',
      'primenet_token',
    ]) {
      final token = prefs.getString(key)?.trim();

      if (token != null && token.isNotEmpty) {
        return token;
      }
    }

    final saved =
        prefs.getString('primenet_trial_activation');

    if (saved != null && saved.isNotEmpty) {
      try {
        final token = _findToken(jsonDecode(saved));

        if (token != null && token.isNotEmpty) {
          await prefs.setString(
            'primenet_session_token',
            token,
          );

          return token;
        }
      } catch (_) {}
    }

    return null;
  }

  Future<void> _loadCachedUsage() async {
    try {
      final prefs =
          await SharedPreferences.getInstance();

      final id =
          prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty ||
          prefs.getString(_cacheDeviceKey) != id) {
        return;
      }

      final saved = prefs.getString(_cacheKey);

      if (saved == null || saved.isEmpty) return;

      final profile = _asMap(jsonDecode(saved));

      if (profile == null || !mounted) return;

      // Do not overwrite a newer server response.
      if (account != null) return;

      setState(() {
        account = profile;
        loading = false;
      });
    } catch (_) {}
  }

  Future<void> _saveCache(
    SharedPreferences prefs,
    Map<String, dynamic> profile,
    String deviceId,
  ) async {
    await prefs.setString(
      _cacheKey,
      jsonEncode(profile),
    );

    await prefs.setString(
      _cacheDeviceKey,
      deviceId,
    );
  }

  Future<void> _clearCache(
    SharedPreferences prefs,
  ) async {
    await prefs.remove(_cacheKey);
    await prefs.remove(_cacheDeviceKey);
  }

  Future<Map<String, dynamic>> _getSession(
    String deviceId,
    String token,
  ) async {
    final client = HttpClient()
      ..connectionTimeout =
          const Duration(seconds: 8)
      ..idleTimeout =
          const Duration(seconds: 10);

    try {
      final request = await client
          .getUrl(
            Uri.parse('$baseUrl/api/client/session'),
          )
          .timeout(const Duration(seconds: 10));

      request.headers
        ..set(
          HttpHeaders.acceptHeader,
          'application/json',
        )
        ..set(
          HttpHeaders.authorizationHeader,
          'Bearer $token',
        )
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

      if (response.statusCode == 401 ||
          response.statusCode == 403) {
        String message =
            'Your PrimeNet session was rejected.';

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
        throw HttpException(
          'Invalid response from PrimeNet server.',
        );
      }

      if (decoded is! Map) {
        throw HttpException(
          'Invalid response from PrimeNet server.',
        );
      }

      final result =
          Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        final message =
            result['message']?.toString() ??
            result['error']?.toString() ??
            'Request failed (HTTP ${response.statusCode}).';

        throw HttpException(message);
      }

      return result;
    } on TimeoutException {
      throw TimeoutException(
        'PrimeNet server did not respond in time.',
      );
    } on SocketException {
      throw const SocketException(
        'Could not reach the PrimeNet server. Check your internet connection.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic>? _extractProfile(
    Map<String, dynamic> result,
  ) {
    Map<String, dynamic>? profile;

    final direct = _asMap(result['profile']);

    if (direct != null) {
      profile = direct;
    }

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
      for (final key in [
        'account',
        'user',
        'client',
      ]) {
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

    for (final source in sources) {
      for (final key in [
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
      ]) {
        if (!merged.containsKey(key) ||
            merged[key] == null) {
          if (source.containsKey(key)) {
            merged[key] = source[key];
          }
        }
      }
    }

    return merged;
  }

  bool _blocked(Map<String, dynamic> profile) {
    final status = profile['status']
            ?.toString()
            .trim()
            .toLowerCase() ??
        '';

    if (profile.containsKey('can_connect') &&
        !_asBool(profile['can_connect'])) {
      return true;
    }

    return status != 'active' && status != 'enabled';
  }

  Future<void> refreshUsage({
    bool showLoader = true,
  }) async {
    if (_refreshing) return;

    _refreshing = true;

    if (showLoader && account == null && mounted) {
      setState(() {
        loading = true;
        errorMessage = null;
      });
    }

    try {
      final prefs =
          await SharedPreferences.getInstance();

      final id =
          prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty) {
        throw Exception(
          'Device ID not found. Open Settings first.',
        );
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
        throw Exception(
          'The panel did not return account information.',
        );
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

        return;
      }

      await _saveCache(
        prefs,
        profile,
        id,
      );

      if (!mounted) return;

      setState(() {
        account = profile;
        errorMessage = null;
        loading = false;
      });
    } on _UsageSessionRejected catch (error) {
      final prefs =
          await SharedPreferences.getInstance();

      await _clearCache(prefs);

      await prefs.remove('primenet_session_token');
      await prefs.remove('primenet_token');

      await prefs.setBool(
        'primenet_trial_activated',
        false,
      );

      if (!mounted) return;

      setState(() {
        account = null;
        errorMessage =
            '${error.message} Activate your account again.';
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      final message = error
          .toString()
          .replaceFirst('Exception: ', '');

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

    final match = RegExp(
      r'^([\d.]+)\s*(B|KB|MB|GB|TB)?$',
    ).firstMatch(raw);

    if (match == null) {
      final parsed = double.tryParse(raw);
      if (parsed == null ||
          !parsed.isFinite ||
          parsed < 0) {
        return 0;
      }
      return parsed.round();
    }

    final amount =
        double.tryParse(match.group(1)!) ?? 0;

    if (!amount.isFinite || amount < 0) return 0;

    const factors = <String, double>{
      'B': 1,
      'KB': 1024,
      'MB': 1048576,
      'GB': 1073741824,
      'TB': 1099511627776,
    };

    return (amount *
            (factors[match.group(2) ?? 'B'] ?? 1))
        .round();
  }

  String _formatBytes(int bytes) {
    if (bytes < 0) bytes = 0;
    if (bytes < 1024) return '$bytes B';

    const units = [
      'KB',
      'MB',
      'GB',
      'TB',
      'PB',
    ];

    double amount = bytes.toDouble();
    var index = -1;

    while (amount >= 1024 &&
        index < units.length - 1) {
      amount /= 1024;
      index++;
    }

    return '${amount.toStringAsFixed(
      amount >= 100 ? 0 : 1,
    )} ${units[index]}';
  }

  dynamic _value(List<String> keys) {
    if (account == null) return null;

    for (final key in keys) {
      final value = account![key];

      if (value != null &&
          value.toString().isNotEmpty) {
        return value;
      }
    }

    return null;
  }

  String _expiry(
    dynamic value, {
    bool time = false,
  }) {
    if (value == null ||
        value.toString().trim().isEmpty) {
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
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${local.day} '
        '${months[local.month - 1]} '
        '${local.year}';
  }

  void _message(
    String message, {
    bool error = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              error ? Colors.red.shade900 : usagePanel,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _activate(String code) async {
    final clean = code.trim().toUpperCase();

    if (clean.isEmpty ||
        !clean.startsWith('PRIME-')) {
      _message(
        'Enter a valid PRIME- trial code.',
        error: true,
      );
      return;
    }

    final prefs =
        await SharedPreferences.getInstance();

    final id =
        prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      _message(
        'Device ID not found. Open Settings first.',
        error: true,
      );
      return;
    }

    if (!mounted) return;

    setState(() => activating = true);

    final client = HttpClient()
      ..connectionTimeout =
          const Duration(seconds: 10);

    try {
      final request = await client
          .postUrl(
            Uri.parse(
              '$baseUrl/api/client/trial/activate',
            ),
          )
          .timeout(const Duration(seconds: 12));

      request.headers
        ..contentType = ContentType.json
        ..set(
          HttpHeaders.acceptHeader,
          'application/json',
        )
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

      final result =
          Map<String, dynamic>.from(decoded);

      final token = _findToken(result);

      if (token == null || token.isEmpty) {
        throw Exception(
          'The panel did not return a session token.',
        );
      }

      await prefs.setString(
        'primenet_trial_code',
        clean,
      );

      await prefs.setString(
        'primenet_trial_activation',
        jsonEncode(result),
      );

      await prefs.setString(
        'primenet_session_token',
        token,
      );

      await prefs.setBool(
        'primenet_trial_activated',
        true,
      );

      await _clearCache(prefs);

      if (!mounted) return;

      setState(() {
        account = null;
        errorMessage = null;
      });

      _message(
        result['message']?.toString() ??
            'Account activated.',
      );

      await refreshUsage(showLoader: false);
    } on TimeoutException {
      _message(
        'Activation request timed out. Try again.',
        error: true,
      );
    } catch (e) {
      _message(
        e.toString().replaceFirst(
          'Exception: ',
          '',
        ),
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
          textCapitalization:
              TextCapitalization.characters,
          style: const TextStyle(
            color: Colors.white,
          ),
          decoration: InputDecoration(
            hintText: 'PRIME-XXXXXXXX',
            hintStyle: const TextStyle(
              color: usageMuted,
            ),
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
              borderSide: const BorderSide(
                color: usageCyan,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext),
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

  Widget _expiryItem(
    String title,
    String value,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 15,
        ),
        margin: const EdgeInsets.symmetric(
          horizontal: 5,
        ),
        decoration: BoxDecoration(
          color: usagePanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: usageBlue.withValues(alpha: .2),
          ),
        ),
        child: Column(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: usageMuted,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _usageRing({
    required int used,
    required int quota,
    required bool hasAccount,
    required bool unlimited,
  }) {
    final double progress = quota > 0
        ? (used / quota).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return SizedBox(
      width: 205,
      height: 205,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 190,
            height: 190,
            child: CircularProgressIndicator(
              value: hasAccount && !unlimited
                  ? progress
                  : 0.0,
              strokeWidth: 11,
              strokeCap: StrokeCap.round,
              backgroundColor:
                  const Color(0xFF263B56),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(
                usageCyan,
              ),
            ),
          ),
          SizedBox(
            width: 165,
            child: Column(
              mainAxisAlignment:
                  MainAxisAlignment.center,
              children: [
                if (loading && !hasAccount)
                  const SizedBox(
                    width: 25,
                    height: 25,
                    child: CircularProgressIndicator(
                      color: usageCyan,
                      strokeWidth: 2.5,
                    ),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hasAccount
                          ? _formatBytes(used)
                          : '—',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 31,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                const SizedBox(height: 7),
                Text(
                  !hasAccount
                      ? '/ —'
                      : unlimited
                          ? '/ Unlimited'
                          : quota > 0
                              ? '/ ${_formatBytes(quota)}'
                              : '/ Not set',
                  style: const TextStyle(
                    color: usageMuted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'DATA USED',
                  style: TextStyle(
                    color: usageCyan,
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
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
    final used = _bytes(_value([
      'traffic_used_bytes',
      'used_bytes',
      'upload_download_bytes',
      'total_used',
      'traffic_used',
      'used',
    ]));

    final quota = _bytes(_value([
      'quota_bytes',
      'traffic_limit_bytes',
      'limit_bytes',
      'total_quota',
      'traffic_limit',
    ]));

    final expiry = _value([
      'expires',
      'expiry',
      'expiry_date',
      'expire_at',
      'expires_at',
    ]);

    final unlimited = _asBool(
      _value(['unlimited']),
    );

    final status = _value([
          'status',
          'account_status',
        ])?.toString() ??
        'Unknown';

    final name = _value([
          'name',
          'visible_name',
          'username',
          'account_name',
        ])?.toString() ??
        'PrimeNet Customer';

    final hasAccount = account != null;

    return Scaffold(
      backgroundColor: usageNavy,
      body: SafeArea(
        child: RefreshIndicator(
          color: usageCyan,
          backgroundColor: usagePanel,
          onRefresh: () => refreshUsage(),
          child: ListView(
            physics:
                const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              20,
              17,
              20,
              28,
            ),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Usage',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: loading
                        ? null
                        : () => refreshUsage(),
                    tooltip: 'Refresh usage',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: usageCyan,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),
              Center(
                child: _usageRing(
                  used: used,
                  quota: quota,
                  hasAccount: hasAccount,
                  unlimited: unlimited,
                ),
              ),
              const SizedBox(height: 20),
              if (hasAccount) ...[
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Account status: $status',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: usageCyan,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (!loading && errorMessage != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(
                    color: usagePanel,
                    borderRadius:
                        BorderRadius.circular(17),
                    border: Border.all(
                      color: usageBlue.withValues(
                        alpha: .22,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: usageGold,
                        size: 27,
                      ),
                      const SizedBox(height: 9),
                      const Text(
                        'Usage unavailable',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: usageMuted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      TextButton(
                        onPressed: () => refreshUsage(),
                        child: const Text(
                          'TRY AGAIN',
                          style: TextStyle(
                            color: usageCyan,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Row(
                children: [
                  _expiryItem(
                    'Expiry date',
                    hasAccount
                        ? _expiry(expiry)
                        : '—',
                  ),
                  _expiryItem(
                    'Expiry time',
                    hasAccount
                        ? _expiry(expiry, time: true)
                        : '—',
                  ),
                ],
              ),
              if (!hasAccount) ...[
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(
                    color: usagePanel,
                    borderRadius:
                        BorderRadius.circular(17),
                    border: Border.all(
                      color: usageBlue.withValues(
                        alpha: .22,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.vpn_key_rounded,
                            color: usageGold,
                            size: 25,
                          ),
                          SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              'Activate your account',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Enter the trial code provided by your seller to activate this device.',
                        style: TextStyle(
                          color: usageMuted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: activating
                              ? null
                              : _showTrialDialog,
                          style:
                              OutlinedButton.styleFrom(
                            foregroundColor: usageCyan,
                            side: BorderSide(
                              color: usageCyan.withValues(
                                alpha: .6,
                              ),
                            ),
                            padding:
                                const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            shape:
                                RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(11),
                            ),
                          ),
                          child: activating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(
                                    color: usageCyan,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'ENTER TRIAL CODE',
                                  style: TextStyle(
                                    fontWeight:
                                        FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 30),
              const Center(
                child: Text(
                  'CREATED BY - NELISEKA AND R.MUKHETHWA',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: usageMuted,
                    fontSize: 9,
                    letterSpacing: .8,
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

class _UsageSessionRejected implements Exception {
  final String message;

  const _UsageSessionRejected(this.message);

  @override
  String toString() => message;
}
