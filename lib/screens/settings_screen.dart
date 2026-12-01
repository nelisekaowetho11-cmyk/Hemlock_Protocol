import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart' show PrimeNetThemeScope;

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color blue = Color(0xFF168CFF);
  static const Color background = Color(0xFF071224);
  static const Color card = Color(0xFF102B4C);
  static const Color muted = Color(0xFF8FA5C2);

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';

  static const String trialEndpoint =
      '/api/client/trial/activate';

  String _deviceId = 'Loading...';

  @override
  void initState() {
    super.initState();
    _loadDeviceId();
  }

  Future<void> _loadDeviceId() async {
    final prefs = await SharedPreferences.getInstance();

    String? id = prefs.getString('primenet_device_id');

    if (id == null || id.isEmpty) {
      final random = Random.secure();

      final value = List.generate(
        32,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();

      id = 'PN-$value';

      await prefs.setString('primenet_device_id', id);
    }

    if (mounted) {
      setState(() => _deviceId = id!);
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: card,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyDeviceId() async {
    if (_deviceId == 'Loading...') return;

    await Clipboard.setData(
      ClipboardData(text: _deviceId),
    );

    _message('Device ID copied successfully.');
  }

  Future<Map<String, dynamic>> _sendTrialCode(
    String code,
  ) async {
    if (_deviceId == 'Loading...' || _deviceId.isEmpty) {
      throw Exception('Device ID is not ready. Please try again.');
    }

    final client = HttpClient();

    try {
      final uri = Uri.parse(
        '$panelUrl$trialEndpoint',
      );

      final request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 25));

      request.headers.contentType = ContentType.json;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json',
      );

      request.write(
        jsonEncode({
          'trial_code': code.trim().toUpperCase(),
          'device_id': _deviceId,
        }),
      );

      final response = await request
          .close()
          .timeout(const Duration(seconds: 25));

      final responseBody = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      Map<String, dynamic> data = {};

      try {
        final decoded = jsonDecode(responseBody);

        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } catch (_) {
        throw Exception(
          'The panel returned an invalid response.',
        );
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          data['success'] != true) {
        final serverMessage =
            data['message'] ??
            data['error'] ??
            'Trial activation was rejected.';

        throw Exception(serverMessage.toString());
      }

      return data;
    } finally {
      client.close(force: true);
    }
  }

  void _showTrialDialog() {
    final controller = TextEditingController();

    bool isLoading = false;
    String? errorMessage;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) {
          return AlertDialog(
            backgroundColor: card,
            title: const Text(
              'Trial code',
              style: TextStyle(color: Colors.white),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  enabled: !isLoading,
                  textCapitalization:
                      TextCapitalization.characters,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Enter your PRIME trial code',
                    hintStyle: const TextStyle(color: muted),
                    enabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: blue),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: blue),
                    ),
                    disabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: muted),
                    ),
                  ),
                ),

                if (errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorMessage!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 13,
                    ),
                  ),
                ],

                if (isLoading) ...[
                  const SizedBox(height: 18),
                  const Center(
                    child: CircularProgressIndicator(
                      color: blue,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text(
                      'Contacting PRIME NET panel...',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: isLoading
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        final code =
                            controller.text.trim().toUpperCase();

                        if (code.isEmpty) {
                          updateDialog(() {
                            errorMessage =
                                'Please enter your trial code.';
                          });
                          return;
                        }

                        if (!code.startsWith('PRIME-')) {
                          updateDialog(() {
                            errorMessage =
                                'Your code must start with PRIME-.';
                          });
                          return;
                        }

                        updateDialog(() {
                          isLoading = true;
                          errorMessage = null;
                        });

                        try {
                          final result =
                              await _sendTrialCode(code);

                          final prefs =
                              await SharedPreferences.getInstance();

                          await prefs.setString(
                            'primenet_trial_code',
                            code,
                          );

                          await prefs.setString(
                            'primenet_trial_activation',
                            jsonEncode(result),
                          );

                          await prefs.setBool(
                            'primenet_trial_activated',
                            true,
                          );

                          if (!mounted) return;

                          Navigator.pop(dialogContext);

                          _message(
                            'Trial code accepted by PRIME NET panel.',
                          );
                        } catch (error) {
                          updateDialog(() {
                            isLoading = false;
                            errorMessage = error
                                .toString()
                                .replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('CONTINUE'),
              ),
            ],
          );
        },
      ),
    ).then((_) => controller.dispose());
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(20),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: blue.withOpacity(0.10),
        ),
      ),
      child: child,
    );
  }

  Widget _heading(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = PrimeNetThemeScope.of(context);

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
          children: [
            const Text(
              'Settings',
              style: TextStyle(
                color: Colors.white,
                fontSize: 27,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 25),

            // DATA LIMIT
            _card(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Data limit',
                    style: TextStyle(
                      color: muted,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Awaiting activation',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: const LinearProgressIndicator(
                      value: 0,
                      minHeight: 10,
                      backgroundColor: Color(0xFF28527C),
                      valueColor:
                          AlwaysStoppedAnimation<Color>(blue),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Usage will appear after account activation.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // EXPIRY AND THEME
            Row(
              children: [
                Expanded(
                  child: _card(
                    padding: const EdgeInsets.all(18),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Expiry date',
                          style: TextStyle(
                            color: muted,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 18),
                        Text(
                          'Not activated',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _card(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Theme',
                          style: TextStyle(
                            color: muted,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                theme.darkMode ? 'Dark' : 'Light',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Switch(
                              value: theme.darkMode,
                              activeThumbColor: blue,
                              onChanged: theme.onThemeChanged,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // TRIAL CODE
            _card(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      CircleAvatar(
                        radius: 25,
                        backgroundColor: Color(0xFF174B80),
                        child: Icon(
                          Icons.key,
                          color: blue,
                          size: 27,
                        ),
                      ),
                      SizedBox(width: 16),
                      Text(
                        'Trial code',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Your Device is not Activated yet? '
                    'No problem enter a Trial code starts with PRIME- '
                    'from your Seller',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: OutlinedButton(
                      onPressed: _showTrialDialog,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: blue,
                        side: const BorderSide(
                          color: blue,
                          width: 1.5,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text(
                        'Enter trial code',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            _heading('Device ID'),

            const SizedBox(height: 15),

            InkWell(
              onTap: _copyDeviceId,
              borderRadius: BorderRadius.circular(18),
              child: _card(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 22,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.copy_rounded,
                      color: blue,
                      size: 29,
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Text(
                        _deviceId == 'Loading...'
                            ? 'Loading Device ID...'
                            : 'Tap here to copy your device ID',
                        style: const TextStyle(
                          color: muted,
                          fontSize: 14,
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
    );
  }
}
