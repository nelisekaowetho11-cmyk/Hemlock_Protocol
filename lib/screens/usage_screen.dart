
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color usageNavy = Color(0xFF071224);
const Color usagePanel = Color(0xFF102B50);
const Color usageBlue = Color(0xFF168CFF);
const Color usageCyan = Color(0xFF00C8FF);
const Color usageGold = Color(0xFFD3AB4B);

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

  @override
  void initState() {
    super.initState();
    refreshUsage();
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client
          .postUrl(Uri.parse('$baseUrl$path'))
          .timeout(const Duration(seconds: 20));

      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));

      final response = await request.close()
          .timeout(const Duration(seconds: 20));

      final responseText =
          await utf8.decoder.bind(response).join();

      final decoded = jsonDecode(responseText);

      if (decoded is! Map) {
        throw Exception('Invalid response from PrimeNet server.');
      }

      final result = Map<String, dynamic>.from(decoded);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        throw Exception(
          result['message'] ??
              result['error'] ??
              'Request failed (${response.statusCode}).',
        );
      }

      return result;
    } finally {
      client.close(force: true);
    }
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

      final result = await postJson(
        '/api/client/status',
        {'device_id': id},
      );

      if (!mounted) return;

      setState(() {
        account = result;
        errorMessage = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        account = null;
        errorMessage = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  Future<void> activateTrial(String code) async {
    final cleanCode = code.trim().toUpperCase();

    if (cleanCode.isEmpty) return;

    if (deviceId == null || deviceId!.isEmpty) {
      await refreshUsage();
      return;
    }

    setState(() => activating = true);

    try {
      final result = await postJson(
        '/api/client/trial/activate',
        {
          'trial_code': cleanCode,
          'device_id': deviceId,
        },
      );

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('primenet_trial_code', cleanCode);
      await prefs.setString(
        'primenet_trial_activation',
        jsonEncode(result),
      );
      await prefs.setBool('primenet_trial_activated', true);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message'] ??
                'Trial code activated successfully.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );

      await refreshUsage(showLoader: false);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.red.shade800,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => activating = false);
      }
    }
  }

  String formatBytes(dynamic value) {
    final bytes = int.tryParse(value?.toString() ?? '') ?? 0;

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

    final date = DateTime.tryParse(value.toString());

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

    return '${local.day} ${months[local.month - 1]}';
  }

  void showTrialDialog() {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: usagePanel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(
              color: usageBlue,
              width: 1,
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: usageBlue),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: usageBlue),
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
                final code = controller.text;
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

  Widget glowCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF153D72),
            Color(0xFF0A1C39),
            Color(0xFF102E58),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: usageBlue.withValues(alpha: 0.65),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: usageBlue.withValues(alpha: 0.18),
            blurRadius: 18,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget expiryItem(String title, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFFB7C8E4),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 19,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final used = int.tryParse(
          account?['traffic_used_bytes']?.toString() ?? '',
        ) ??
        0;

    final quota = int.tryParse(
          account?['quota_bytes']?.toString() ?? '',
        ) ??
        0;

    final progress = quota > 0
        ? (used / quota).clamp(0.0, 1.0).toDouble()
        : 0.0;

    final hasAccount = account != null;

    return Scaffold(
      backgroundColor: usageNavy,
      appBar: AppBar(
        backgroundColor: usageNavy,
        elevation: 0,
        title: const Text(
          'Usage',
          style: TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: loading ? null : () => refreshUsage(),
            icon: const Icon(
              Icons.refresh,
              color: usageCyan,
            ),
            tooltip: 'Refresh usage',
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned(
            top: 30,
            left: -100,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: usageBlue.withValues(alpha: 0.09),
                boxShadow: [
                  BoxShadow(
                    color: usageBlue.withValues(alpha: 0.12),
                    blurRadius: 90,
                    spreadRadius: 30,
                  ),
                ],
              ),
            ),
          ),
          RefreshIndicator(
            color: usageCyan,
            backgroundColor: usagePanel,
            onRefresh: refreshUsage,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 25),
              children: [
                const SizedBox(height: 12),

                // DATA USAGE RING
                Center(
                  child: SizedBox(
                    width: 230,
                    height: 230,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 230,
                          height: 230,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: usageCyan.withValues(alpha: 0.15),
                                blurRadius: 35,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 210,
                          height: 210,
                          child: CircularProgressIndicator(
                            value: hasAccount ? progress : 0,
                            strokeWidth: 14,
                            strokeCap: StrokeCap.round,
                            backgroundColor: const Color(0xFF536B94),
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(
                              usageCyan,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 180,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (loading)
                                const CircularProgressIndicator(
                                  color: usageCyan,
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
                                      fontSize: 35,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 5),
                              Text(
                                hasAccount
                                    ? quota > 0
                                        ? '/ ${formatBytes(quota)}'
                                        : '/ Unlimited'
                                    : '/ —',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                if (loading)
                  const Center(
                    child: Text(
                      'Loading account usage...',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),

                if (!loading && errorMessage != null)
                  glowCard(
                    child: Column(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: usageCyan,
                          size: 34,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Usage unavailable',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: () => refreshUsage(),
                          icon: const Icon(
                            Icons.refresh,
                            color: usageCyan,
                          ),
                          label: const Text(
                            'TRY AGAIN',
                            style: TextStyle(color: usageCyan),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 22),

                // EXPIRY DETAILS
                Row(
                  children: [
                    expiryItem(
                      'Expiry date',
                      hasAccount
                          ? formatExpiry(account?['expires'])
                          : '—',
                    ),
                    expiryItem(
                      'Expiry Time',
                      hasAccount
                          ? formatExpiry(
                              account?['expires'],
                              time: true,
                            )
                          : '—',
                    ),
                  ],
                ),

                const SizedBox(height: 25),

                // TRIAL CODE CARD
                glowCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  usageCyan,
                                  usageBlue,
                                ],
                              ),
                            ),
                            child: const Icon(
                              Icons.vpn_key_rounded,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Trial code',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      Text(
                        hasAccount
                            ? 'Your device is activated. Your account usage and expiry information are shown above.'
                            : 'Your device is not activated yet? No problem. Enter the Trial Code provided by your seller.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),

                      const SizedBox(height: 18),

                      Center(
                        child: OutlinedButton(
                          onPressed: activating
                              ? null
                              : showTrialDialog,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: usageCyan,
                            side: const BorderSide(
                              color: usageCyan,
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 25,
                              vertical: 12,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          child: activating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: usageCyan,
                                  ),
                                )
                              : const Text(
                                  'Enter trial code',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                const Center(
                  child: Text(
                    'Created by Neliseka Mdunge',
                    style: TextStyle(
                      color: usageCyan,
                      fontSize: 12,
                    ),
                  ),
                ),

                const SizedBox(height: 15),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
