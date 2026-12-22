
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color usageNavy = Color(0xFF050E20);
const Color usagePanel = Color(0xFF0B2B59);
const Color usageBlue = Color(0xFF087BFF);
const Color usageCyan = Color(0xFF00C8FF);
const Color usageGold = Color(0xFFFFC928);
const Color usageMuted = Color(0xFF9BB5D8);

class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  static const String baseUrl = 'https://primenet-vpn.onrender.com';

  Map<String, dynamic>? account;
  bool loading = true;
  bool activating = false;
  String? errorMessage;
  String? deviceId;
  String? sessionToken;

  @override
  void initState() {
    super.initState();
    refreshUsage();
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
      if (token != null && token.isNotEmpty) return token;
    }

    for (final key in ['data', 'account', 'user', 'client']) {
      final found = _findToken(value[key]);
      if (found != null) return found;
    }

    return null;
  }

  Future<String?> _loadToken(SharedPreferences prefs) async {
    for (final key in [
      'primenet_session_token',
      'primenet_token',
    ]) {
      final value = prefs.getString(key)?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }

    final saved = prefs.getString('primenet_trial_activation');
    if (saved != null && saved.isNotEmpty) {
      try {
        final decoded = jsonDecode(saved);
        final token = _findToken(decoded);

        if (token != null) {
          await prefs.setString('primenet_session_token', token);
          return token;
        }
      } catch (_) {}
    }

    return null;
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

      request.headers.contentType = ContentType.json;

      if (token != null && token.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $token',
        );
      }

      if (id != null && id.isNotEmpty) {
        request.headers.set('X-Device-Id', id);
      }

      if (body != null) {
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
        throw Exception('Invalid response from PrimeNet server.');
      }

      if (decoded is! Map) {
        throw Exception('Invalid response from PrimeNet server.');
      }

      final result = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        throw Exception(
          result['message']?.toString() ??
              result['error']?.toString() ??
              'Request failed (${response.statusCode}).',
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

    for (final key in ['account', 'user', 'client']) {
      final map = _asMap(result[key]);
      if (map != null) return map;
    }

    if (result.containsKey('traffic_used_bytes') ||
        result.containsKey('quota_bytes') ||
        result.containsKey('expires')) {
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

  Future<void> refreshUsage({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        loading = true;
        errorMessage = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();

      final id = prefs.getString('primenet_device_id') ?? '';
      if (id.isEmpty) {
        throw Exception(
          'Device ID not found. Open Settings first.',
        );
      }

      deviceId = id;
      sessionToken = await _loadToken(prefs);

      if (sessionToken == null || sessionToken!.isEmpty) {
        throw Exception(
          'No valid session token found. Activate your trial after the panel has been updated to issue a session token.',
        );
      }

      final result = await _request(
        'GET',
        '/api/client/session',
        token: sessionToken,
        id: id,
      );

      final profile = _extractProfile(result);

      if (profile == null) {
        throw Exception(
          'The server did not return account profile information.',
        );
      }

      if (!mounted) return;

      setState(() {
        account = profile;
        errorMessage = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e.toString().replaceFirst(
          'Exception: ',
          '',
        );
        loading = false;
      });
    }
  }

  Future<void> activateTrial(String code) async {
    final cleanCode = code.trim().toUpperCase();

    if (cleanCode.isEmpty || !cleanCode.startsWith('PRIME-')) {
      _message('Enter a valid PRIME- trial code.');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString('primenet_device_id') ?? '';

    if (id.isEmpty) {
      _message('Device ID not found. Open Settings first.');
      return;
    }

    deviceId = id;

    if (!mounted) return;
    setState(() => activating = true);

    try {
      final result = await _request(
        'POST',
        '/api/client/trial/activate',
        body: {
          'trial_code': cleanCode,
          'device_id': id,
        },
      );

      await prefs.setString('primenet_trial_code', cleanCode);
      await prefs.setString(
        'primenet_trial_activation',
        jsonEncode(result),
      );
      await prefs.setBool('primenet_trial_activated', true);

      final returnedToken = _findToken(result);

      if (returnedToken != null) {
        await prefs.setString(
          'primenet_session_token',
          returnedToken,
        );
        sessionToken = returnedToken;
      }

      if (!mounted) return;

      _message(
        result['message']?.toString() ??
            'Trial activation request completed.',
      );

      await refreshUsage(showLoader: false);
    } catch (e) {
      if (!mounted) return;

      _message(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => activating = false);
      }
    }
  }

  void _message(String value, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor:
            isError ? Colors.red.shade800 : const Color(0xFF123D70),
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
      final amount = double.tryParse(match.group(1)!) ?? 0;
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

    while (amount >= 1024 && index < units.length - 1) {
      amount /= 1024;
      index++;
    }

    return '${amount.toStringAsFixed(amount >= 100 ? 0 : 1)} ${units[index]}';
  }

  String formatExpiry(dynamic value, {bool time = false}) {
    if (value == null || value.toString().isEmpty) {
      return 'Not set';
    }

    DateTime? date;

    if (value is num) {
      final number = value.toInt();
      date = DateTime.fromMillisecondsSinceEpoch(
        number > 9999999999 ? number : number * 1000,
        isUtc: true,
      );
    } else {
      date = DateTime.tryParse(value.toString());
    }

    if (date == null) return 'Not set';

    final local = date.toLocal();

    if (time) {
      final hour = local.hour.toString().padLeft(2, '0');
      final minute = local.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  void showTrialDialog() {
    final controller = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: usagePanel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: usageBlue.withValues(alpha: 0.8),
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
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'PRIME-XXXXXXXX',
              hintStyle: const TextStyle(color: Colors.white54),
              filled: true,
              fillColor: usageNavy,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: usageBlue),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: usageCyan,
                  width: 1.5,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                'CANCEL',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: usageCyan,
                foregroundColor: usageNavy,
              ),
              onPressed: () {
                final code = controller.text.trim();
                Navigator.pop(dialogContext);
                activateTrial(code);
              },
              child: const Text(
                'ACTIVATE',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    ).then((_) => controller.dispose());
  }

  Widget _glowCard({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(17),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF12427F),
            Color(0xFF09234B),
            Color(0xFF10366A),
          ],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: usageBlue.withValues(alpha: 0.7),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: usageBlue.withValues(alpha: 0.2),
            blurRadius: 20,
            spreadRadius: 1,
          ),
        ],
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
    final progress = quota > 0
        ? (used / quota).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return SizedBox(
      width: 220,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 215,
            height: 215,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: usageCyan.withValues(alpha: 0.13),
                  blurRadius: 35,
                  spreadRadius: 5,
                ),
              ],
            ),
          ),
          SizedBox(
            width: 205,
            height: 205,
            child: CircularProgressIndicator(
              value: hasAccount && !unlimited ? progress : 0,
              strokeWidth: 14,
              strokeCap: StrokeCap.round,
              backgroundColor: const Color(0xFF526B96),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(usageCyan),
            ),
          ),
          SizedBox(
            width: 175,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  const SizedBox(
                    width: 29,
                    height: 29,
                    child: CircularProgressIndicator(
                      color: usageCyan,
                      strokeWidth: 3,
                    ),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hasAccount ? formatBytes(used) : '—',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 35,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                const SizedBox(height: 5),
                Text(
                  hasAccount
                      ? unlimited
                          ? '/Unlimited'
                          : quota > 0
                              ? '/${formatBytes(quota)}'
                              : '/Not set'
                      : '/—',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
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

  Widget _expiryItem(String title, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: usageMuted,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _trialCard(bool hasAccount) {
    return _glowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [usageCyan, usageBlue],
                  ),
                ),
                child: const Icon(
                  Icons.vpn_key_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Trial code',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hasAccount
                ? 'Your device is activated. Your account usage and expiry information are shown above.'
                : 'Your device is not activated yet. Enter the Trial Code provided by your seller.',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: activating ? null : showTrialDialog,
              style: OutlinedButton.styleFrom(
                foregroundColor: usageCyan,
                side: const BorderSide(
                  color: usageCyan,
                  width: 1.4,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                shape: const StadiumBorder(),
              ),
              child: activating
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        color: usageCyan,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Enter trial code',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

    final unlimited = accountValue(['unlimited']) == true;
    final status = accountValue(['status'])?.toString() ?? 'Unknown';
    final name = accountValue(['name', 'visible_name', 'username'])
            ?.toString() ??
        'PrimeNet customer';

    final hasAccount = account != null;

    return Scaffold(
      backgroundColor: usageNavy,
      body: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(
              painter: _UsageBackgroundPainter(),
            ),
          ),
          SafeArea(
            child: RefreshIndicator(
              color: usageCyan,
              backgroundColor: usagePanel,
              onRefresh: refreshUsage,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(19, 17, 19, 25),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Usage',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed:
                            loading ? null : () => refreshUsage(),
                        tooltip: 'Refresh usage',
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: usageCyan,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Center(
                    child: _usageRing(
                      used: used,
                      quota: quota,
                      hasAccount: hasAccount,
                      unlimited: unlimited,
                    ),
                  ),
                  const SizedBox(height: 22),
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
                    const SizedBox(height: 5),
                    Text(
                      'Account status: $status',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: usageCyan,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (!loading && errorMessage != null)
                    _glowCard(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: usageCyan,
                            size: 29,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Usage unavailable',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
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
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      _expiryItem(
                        'Expiry date',
                        hasAccount ? formatExpiry(expiry) : '—',
                      ),
                      _expiryItem(
                        'Expiry time',
                        hasAccount
                            ? formatExpiry(expiry, time: true)
                            : '—',
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _trialCard(hasAccount),
                  const SizedBox(height: 25),
                  const Center(
                    child: Text(
                      'CREATED BY - NELISEKA AND R.MUKHETHWA',
                      style: TextStyle(
                        color: usageCyan,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageBackgroundPainter extends CustomPainter {
  const _UsageBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF06152F),
          Color(0xFF020A19),
          Color(0xFF061B3B),
          Color(0xFF020918),
        ],
      ).createShader(rect);

    canvas.drawRect(rect, background);

    final glow = Paint()
      ..color = usageBlue.withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        65,
      );

    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.3),
      size.width * 0.4,
      glow,
    );

    canvas.drawCircle(
      Offset(size.width * 0.1, size.height * 0.75),
      size.width * 0.38,
      glow,
    );

    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..shader = const LinearGradient(
        colors: [
          Color(0x000078FF),
          Color(0xFF006EFF),
          Color(0xFF00C8FF),
          Color(0xFF087BFF),
          Color(0x000078FF),
        ],
      ).createShader(rect);

    final waveOne = Path()
      ..moveTo(-size.width * 0.2, size.height * 0.28)
      ..cubicTo(
        size.width * 0.25,
        size.height * 0.15,
        size.width * 0.43,
        size.height * 0.46,
        size.width * 1.15,
        size.height * 0.23,
      );

    final waveTwo = Path()
      ..moveTo(-size.width * 0.2, size.height * 0.74)
      ..cubicTo(
        size.width * 0.3,
        size.height * 0.61,
        size.width * 0.55,
        size.height * 0.95,
        size.width * 1.2,
        size.height * 0.7,
      );

    final waveThree = Path()
      ..moveTo(-size.width * 0.15, size.height * 0.9)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.76,
        size.width * 0.7,
        size.height * 1.08,
        size.width * 1.2,
        size.height * 0.85,
      );

    final waveGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..color = usageCyan.withValues(alpha: 0.07)
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        12,
      );

    canvas.drawPath(waveOne, waveGlow);
    canvas.drawPath(waveTwo, waveGlow);
    canvas.drawPath(waveOne, wavePaint);
    canvas.drawPath(waveTwo, wavePaint);

    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = usageBlue.withValues(alpha: 0.3);

    canvas.drawPath(waveThree, thin);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
