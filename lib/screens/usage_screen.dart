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
const Color usageGreen = Color(0xFF00D99A);

class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  static const String baseUrl =
      'https://primenet-vpn.onrender.com';

  static const String _cacheKey = 'primenet_cached_usage_profile';
  static const String _cacheTimeKey = 'primenet_cached_usage_time';
  static const String _cacheDeviceKey = 'primenet_cached_usage_device';
  static const Duration _refreshInterval = Duration(seconds: 60);

  Map<String, dynamic>? account;

  bool loading = true;
  bool activating = false;
  bool _refreshing = false;

  String? errorMessage;
  String? deviceId;
  String? sessionToken;

  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadCachedUsage();
    refreshUsage(showLoader: true);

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
    ]) {
      final found = _findToken(value[key]);

      if (found != null) return found;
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
      final value = prefs.getString(key)?.trim();

      if (value != null && value.isNotEmpty) {
        return value;
      }
    }

    final saved =
        prefs.getString('primenet_trial_activation');

    if (saved != null && saved.isNotEmpty) {
      try {
        final decoded = jsonDecode(saved);
        final token = _findToken(decoded);

        if (token != null) {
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
      final prefs = await SharedPreferences.getInstance();

      final id =
          prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty) return;

      final cachedDevice =
          prefs.getString(_cacheDeviceKey);

      if (cachedDevice != id) {
        await _clearUsageCache(prefs);
        return;
      }

      final saved = prefs.getString(_cacheKey);

      if (saved == null || saved.isEmpty) return;

      final decoded = jsonDecode(saved);
      final profile = _asMap(decoded);

      if (profile == null) return;

      if (!mounted) return;

      setState(() {
        account = profile;
        deviceId = id;
        loading = false;
      });
    } catch (_) {}
  }

  Future<void> _saveUsageCache(
    SharedPreferences prefs,
    Map<String, dynamic> profile,
    String id,
  ) async {
    try {
      await prefs.setString(
        _cacheKey,
        jsonEncode(profile),
      );

      await prefs.setInt(
        _cacheTimeKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      await prefs.setString(
        _cacheDeviceKey,
        id,
      );
    } catch (_) {}
  }

  Future<void> _clearUsageCache(
    SharedPreferences prefs,
  ) async {
    await prefs.remove(_cacheKey);
    await prefs.remove(_cacheTimeKey);
    await prefs.remove(_cacheDeviceKey);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? id,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final uri = Uri.parse('$baseUrl$path');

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
        'X-Device-Platform',
        'Android',
      );

      if (token != null && token.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $token',
        );
      }

      if (id != null && id.isNotEmpty) {
        request.headers.set(
          'X-Device-Id',
          id,
        );
      }

      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(
            const Duration(seconds: 25),
          );

      final responseText = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 25));

      dynamic decoded;

      try {
        decoded = jsonDecode(responseText);
      } catch (_) {
        throw Exception(
          'Invalid response from PrimeNet server.',
        );
      }

      if (decoded is! Map) {
        throw Exception(
          'Invalid response from PrimeNet server.',
        );
      }

      final result = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        final message =
            result['message']?.toString() ??
            result['error']?.toString() ??
            'Request failed (${response.statusCode}).';

        throw HttpException(
          '$message [HTTP ${response.statusCode}]',
        );
      }

      return result;
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic>? _extractProfile(
    Map<String, dynamic> result,
  ) {
    final direct = _asMap(result['profile']);

    if (direct != null) return direct;

    final data = _asMap(result['data']);

    if (data != null) {
      final nested = _asMap(data['profile']);

      if (nested != null) return nested;

      if (data.containsKey('traffic_used_bytes') ||
          data.containsKey('quota_bytes') ||
          data.containsKey('expires')) {
        return data;
      }
    }

    for (final key in [
      'account',
      'user',
      'client',
    ]) {
      final map = _asMap(result[key]);

      if (map != null) return map;
    }

    if (result.containsKey('traffic_used_bytes') ||
        result.containsKey('quota_bytes') ||
        result.containsKey('expires') ||
        result.containsKey('account_name')) {
      return result;
    }

    return null;
  }

  dynamic accountValue(List<String> keys) {
    if (account == null) return null;

    for (final key in keys) {
      final value = account![key];

      if (value != null && value.toString().isNotEmpty) {
        return value;
      }
    }

    return null;
  }

  bool _isAccountBlocked(Map<String, dynamic> profile) {
    final status = profile['status']
        ?.toString()
        .trim()
        .toLowerCase();

    final canConnect = profile['can_connect'];

    if (canConnect == false) return true;

    if (status != null &&
        [
          'inactive',
          'disabled',
          'revoked',
          'expired',
          'quota_reached',
          'killed',
          'blocked',
        ].contains(status)) {
      return true;
    }

    return false;
  }

  Future<void> refreshUsage({
    bool showLoader = true,
  }) async {
    if (_refreshing) return;

    _refreshing = true;

    if (showLoader && mounted && account == null) {
      setState(() {
        loading = true;
        errorMessage = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();

      final id =
          prefs.getString('primenet_device_id') ?? '';

      if (id.isEmpty) {
        throw Exception(
          'Device ID not found. Open Settings first.',
        );
      }

      deviceId = id;

      final token = await _loadToken(prefs);

      if (token == null || token.isEmpty) {
        throw Exception(
          'No panel session found. Activate your account first.',
        );
      }

      sessionToken = token;

      final result = await _request(
        'GET',
        '/api/client/session',
        token: token,
        id: id,
      );

      final profile = _extractProfile(result);

      if (profile == null) {
        throw Exception(
          'The panel did not return account information.',
        );
      }

      if (_isAccountBlocked(profile)) {
        await _clearUsageCache(prefs);

        await prefs.remove('primenet_session_token');
        await prefs.remove('primenet_token');
        await prefs.setBool(
          'primenet_trial_activated',
          false,
        );

        if (!mounted) return;

        setState(() {
          account = profile;
          errorMessage =
              'This account is inactive, expired, or has reached its data limit.';
          loading = false;
        });

        return;
      }

      await _saveUsageCache(
        prefs,
        profile,
        id,
      );

      final returnedToken = _findToken(result);

      if (returnedToken != null &&
          returnedToken.isNotEmpty &&
          returnedToken != token) {
        await prefs.setString(
          'primenet_session_token',
          returnedToken,
        );

        sessionToken = returnedToken;
      }

      if (!mounted) return;

      setState(() {
        account = profile;
        errorMessage = null;
        loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      final message = error
          .toString()
          .replaceFirst('Exception: ', '');

      final invalidSession =
          message.contains('HTTP 401') ||
          message.contains('HTTP 403');

      if (invalidSession) {
        final prefs = await SharedPreferences.getInstance();

        await _clearUsageCache(prefs);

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
              'Your PrimeNet session is invalid or expired. Activate your account again.';
          loading = false;
        });
      } else {
        setState(() {
          errorMessage = message;
          loading = false;
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> activateTrial(String code) async {
    final cleanCode = code.trim().toUpperCase();

    if (cleanCode.isEmpty ||
        !cleanCode.startsWith('PRIME-')) {
      _message('Enter a valid PRIME- trial code.');
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    final id =
        prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      _message(
        'Device ID not found. Open Settings first.',
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      activating = true;
    });

    try {
      final result = await _request(
        'POST',
        '/api/client/trial/activate',
        body: {
          'trial_code': cleanCode,
          'device_id': id,
        },
        id: id,
      );

      final returnedToken = _findToken(result);

      if (returnedToken == null ||
          returnedToken.isEmpty) {
        throw Exception(
          'The panel did not return a session token.',
        );
      }

      await prefs.setString(
        'primenet_trial_code',
        cleanCode,
      );

      await prefs.setString(
        'primenet_trial_activation',
        jsonEncode(result),
      );

      await prefs.setString(
        'primenet_session_token',
        returnedToken,
      );

      await prefs.remove('primenet_token');

      await prefs.setBool(
        'primenet_trial_activated',
        true,
      );

      await _clearUsageCache(prefs);

      sessionToken = returnedToken;
      deviceId = id;

      if (!mounted) return;

      _message(
        result['message']?.toString() ??
            'Account activation completed.',
      );

      await refreshUsage(showLoader: false);
    } catch (error) {
      if (!mounted) return;

      _message(
        error.toString().replaceFirst(
          'Exception: ',
          '',
        ),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          activating = false;
        });
      }
    }
  }

  void _message(
    String value, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(value),
          backgroundColor:
              isError ? Colors.red.shade900 : usagePanel,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  int _bytes(dynamic value) {
    if (value is num) return value.toInt();

    if (value == null) return 0;

    final text = value.toString().trim().toUpperCase();

    final match = RegExp(
      r'^([\d.]+)\s*(B|KB|MB|GB|TB)?$',
    ).firstMatch(text);

    if (match != null) {
      final amount =
          double.tryParse(match.group(1)!) ?? 0.0;

      final unit = match.group(2) ?? 'B';

      const multipliers = {
        'B': 1,
        'KB': 1024,
        'MB': 1024 * 1024,
        'GB': 1024 * 1024 * 1024,
        'TB': 1024 * 1024 * 1024 * 1024,
      };

      return (amount * multipliers[unit]!).round();
    }

    return int.tryParse(text) ?? 0;
  }

  String formatBytes(dynamic value) {
    final bytes = _bytes(value);

    if (bytes < 1024) return '$bytes B';

    const units = ['KB', 'MB', 'GB', 'TB'];

    double amount = bytes.toDouble();
    int index = -1;

    while (amount >= 1024 &&
        index < units.length - 1) {
      amount /= 1024;
      index++;
    }

    return '${amount.toStringAsFixed(
      amount >= 100 ? 0 : 1,
    )} ${units[index]}';
  }

  String formatExpiry(
    dynamic value, {
    bool time = false,
  }) {
    if (value == null ||
        value.toString().trim().isEmpty) {
      return 'Not set';
    }

    DateTime? date;

    if (value is num) {
      final number = value.toInt();

      date = DateTime.fromMillisecondsSinceEpoch(
        number > 9999999999
            ? number
            : number * 1000,
        isUtc: true,
      );
    } else {
      date = DateTime.tryParse(value.toString());
    }

    if (date == null) return 'Not set';

    final local = date.toLocal();

    if (time) {
      final hour =
          local.hour.toString().padLeft(2, '0');

      final minute =
          local.minute.toString().padLeft(2, '0');

      return '$hour:$minute';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr',
      'May', 'Jun', 'Jul', 'Aug',
      'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${local.day} '
        '${months[local.month - 1]} '
        '${local.year}';
  }

  void showTrialDialog() {
    final controller = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: usagePanel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: usageBlue.withValues(alpha: 0.45),
            ),
          ),
          title: const Text(
            'Enter Trial Code',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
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
                  color: usageBlue.withValues(alpha: 0.5),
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
              style: ElevatedButton.styleFrom(
                backgroundColor: usageBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: activating
                  ? null
                  : () {
                      final code = controller.text.trim();
                      Navigator.pop(dialogContext);
                      activateTrial(code);
                    },
              child: const Text('ACTIVATE'),
            ),
          ],
        );
      },
    ).then((_) => controller.dispose());
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(17),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: usagePanel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: usageBlue.withValues(alpha: 0.22),
        ),
      ),
      child: child,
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
              backgroundColor: const Color(0xFF263B56),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(
                usageCyan,
              ),
            ),
          ),
          SizedBox(
            width: 165,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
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
                          ? formatBytes(used)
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
                              ? '/ ${formatBytes(quota)}'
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
            color: usageBlue.withValues(alpha: 0.2),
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

  Widget _trialCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.vpn_key_rounded,
                color: usageGold,
                size: 25,
              ),
              const SizedBox(width: 11),
              const Expanded(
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
            'Enter the trial code provided by your seller '
            'to activate this device.',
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
              onPressed:
                  activating ? null : showTrialDialog,
              style: OutlinedButton.styleFrom(
                foregroundColor: usageCyan,
                side: BorderSide(
                  color: usageCyan.withValues(alpha: 0.6),
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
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
                  : const Text(
                      'ENTER TRIAL CODE',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final used = _bytes(accountValue([
      'traffic_used_bytes',
      'used_bytes',
      'upload_download_bytes',
      'total_used',
      'traffic_used',
    ]));

    final quota = _bytes(accountValue([
      'quota_bytes',
      'traffic_limit_bytes',
      'limit_bytes',
      'total_quota',
      'traffic_limit',
    ]));

    final expiry = accountValue([
      'expires',
      'expiry',
      'expiry_date',
      'expire_at',
      'expires_at',
    ]);

    final unlimited =
        accountValue(['unlimited']) == true;

    final status = accountValue([
          'status',
          'account_status',
        ])?.toString() ??
        'Unknown';

    final name = accountValue([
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
            physics: const AlwaysScrollableScrollPhysics(),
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
                _card(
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
                        ? formatExpiry(expiry)
                        : '—',
                  ),
                  _expiryItem(
                    'Expiry time',
                    hasAccount
                        ? formatExpiry(
                            expiry,
                            time: true,
                          )
                        : '—',
                  ),
                ],
              ),

              if (!hasAccount) ...[
                const SizedBox(height: 22),
                _trialCard(),
              ],

              const SizedBox(height: 30),

              const Center(
                child: Text(
                  'CREATED BY - NELISEKA AND R.MUKHETHWA',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: usageMuted,
                    fontSize: 9,
                    letterSpacing: 0.8,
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
