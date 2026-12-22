
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color blue = Color(0xFF168CFF);
  static const Color cyan = Color(0xFF00C8FF);
  static const Color background = Color(0xFF071224);
  static const Color card = Color(0xFF101F36);
  static const Color muted = Color(0xFF8FA5C2);
  static const Color gold = Color(0xFFD3AB4B);

  static const String panelUrl =
      'https://primenet-vpn.onrender.com';

  static const String trialEndpoint =
      '/api/client/trial/activate';

  static const String latestReleaseApi =
      'https://api.github.com/repos/'
      'nelisekaowetho11-cmyk/Hemlock_Protocol/releases/latest';

  static const MethodChannel _updater =
      MethodChannel('primenet_vpn/updater');

  static const Set<String> _allowedDownloadHosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  String installedVersion = '1.0.0';
  String installedBuildNumber = '0';
  String _deviceId = 'Loading...';

  bool _checkingUpdates = false;
  bool _versionLoaded = false;
  bool _downloading = false;

  double _downloadProgress = 0;
  int _downloadedBytes = 0;
  int _totalDownloadBytes = 0;

  String? _latestVersion;
  String? _downloadUrl;
  int? _downloadBytes;
  int? _latestBuildNumber;
  String? _updateError;

  StateSetter? _updateSheetState;

  bool get _hasNewerVersion {
    if (_latestVersion == null) return false;

    final comparison = _compareVersions(
      _latestVersion!,
      installedVersion,
    );

    if (comparison > 0) return true;
    if (comparison < 0) return false;

    return (_latestBuildNumber ?? 0) >
        (int.tryParse(installedBuildNumber) ?? 0);
  }

  @override
  void initState() {
    super.initState();
    _loadDeviceId();
    _loadInstalledVersion();
  }

  void _refreshUpdateSheet() {
    if (mounted) {
      _updateSheetState?.call(() {});
    }
  }

  Future<void> _loadInstalledVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();

      if (!mounted) return;

      setState(() {
        installedVersion = info.version;
        installedBuildNumber = info.buildNumber;
        _versionLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _versionLoaded = false);
    }
  }

  Future<void> _loadDeviceId() async {
    try {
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
    } catch (_) {
      if (mounted) {
        setState(
          () => _deviceId = 'Unable to load Device ID',
        );
      }
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: card,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _contactOwner() async {
    final uri = Uri.parse('https://wa.me/27728582891');

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        _message('Could not open WhatsApp.');
      }
    } catch (_) {
      if (mounted) _message('Could not open WhatsApp.');
    }
  }

  Future<void> _copyDeviceId() async {
    if (_deviceId == 'Loading...' ||
        _deviceId == 'Unable to load Device ID') {
      _message('Device ID is not ready yet.');
      return;
    }

    await Clipboard.setData(
      ClipboardData(text: _deviceId),
    );

    _message('Device ID copied successfully.');
  }

  Future<Map<String, dynamic>> _sendTrialCode(
    String code,
  ) async {
    if (_deviceId == 'Loading...' ||
        _deviceId.isEmpty ||
        _deviceId == 'Unable to load Device ID') {
      throw Exception(
        'Device ID is not ready. Please try again.',
      );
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

      request.write(jsonEncode({
        'trial_code': code.trim().toUpperCase(),
        'device_id': _deviceId,
      }));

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
        throw Exception(
          (data['message'] ??
                  data['error'] ??
                  'Trial activation was rejected.')
              .toString(),
        );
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
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) {
          return AlertDialog(
            backgroundColor: card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(23),
              side: BorderSide(
                color: cyan.withValues(alpha: 0.35),
              ),
            ),
            title: const Row(
              children: [
                Icon(
                  Icons.vpn_key_rounded,
                  color: cyan,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Activate account',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter the trial code provided by your seller.',
                  style: TextStyle(
                    color: muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 17),
                TextField(
                  controller: controller,
                  enabled: !isLoading,
                  textCapitalization:
                      TextCapitalization.characters,
                  style: const TextStyle(
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                  decoration: InputDecoration(
                    hintText: 'PRIME-XXXXXXXX',
                    hintStyle: const TextStyle(color: muted),
                    filled: true,
                    fillColor: background,
                    prefixIcon: const Icon(
                      Icons.key,
                      color: cyan,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide(
                        color: blue.withValues(alpha: 0.5),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: const BorderSide(
                        color: cyan,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorMessage!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (isLoading) ...[
                  const SizedBox(height: 18),
                  const CircularProgressIndicator(
                    color: gold,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Contacting PrimeNet panel...',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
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
                child: const Text(
                  'CANCEL',
                  style: TextStyle(color: muted),
                ),
              ),
              ElevatedButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        final code = controller.text
                            .trim()
                            .toUpperCase();

                        if (code.isEmpty ||
                            !code.startsWith('PRIME-')) {
                          updateDialog(() {
                            errorMessage = code.isEmpty
                                ? 'Please enter your trial code.'
                                : 'Your code must start with PRIME-.';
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

                          if (!mounted ||
                              !dialogContext.mounted) {
                            return;
                          }

                          Navigator.pop(dialogContext);

                          _message(
                            'Trial code accepted by PrimeNet panel.',
                          );
                        } catch (error) {
                          if (!dialogContext.mounted) return;

                          updateDialog(() {
                            isLoading = false;
                            errorMessage = error
                                .toString()
                                .replaceFirst('Exception: ', '');
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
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

  List<int>? _versionParts(String version) {
    final match = RegExp(
      r'^\s*v?(\d+)\.(\d+)\.(\d+)(?:[+-].*)?\s*$',
      caseSensitive: false,
    ).firstMatch(version);

    if (match == null) return null;

    return [
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ];
  }

  int _compareVersions(String a, String b) {
    final first = _versionParts(a);
    final second = _versionParts(b);

    if (first == null || second == null) return 0;

    for (int i = 0; i < 3; i++) {
      if (first[i] > second[i]) return 1;
      if (first[i] < second[i]) return -1;
    }

    return 0;
  }

  int? _buildFromTag(String tag) {
    final match = RegExp(
      r'^v?(\d+)\.(\d+)\.(\d+)(?:-(\d+))?$',
      caseSensitive: false,
    ).firstMatch(tag.trim());

    if (match == null) return null;

    return int.tryParse(
      match.group(4) ?? match.group(3)!,
    );
  }

  Future<void> _checkUpdates() async {
    if (_checkingUpdates) return;

    if (!_versionLoaded) {
      await _loadInstalledVersion();

      if (!_versionLoaded) {
        if (mounted) {
          setState(() {
            _updateError =
                'Could not read the installed app version. '
                'Please restart the app and try again.';
          });
        }

        _refreshUpdateSheet();
        return;
      }
    }

    setState(() {
      _checkingUpdates = true;
      _updateError = null;
      _latestVersion = null;
      _downloadUrl = null;
      _downloadBytes = null;
      _latestBuildNumber = null;
    });

    _refreshUpdateSheet();

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final request = await client
          .getUrl(Uri.parse(latestReleaseApi))
          .timeout(const Duration(seconds: 25));

      request.headers.set(
        HttpHeaders.userAgentHeader,
        'PrimeNet-VPN',
      );

      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );

      request.headers.set(
        'Cache-Control',
        'no-cache',
      );

      final response = await request
          .close()
          .timeout(const Duration(seconds: 25));

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      if (response.statusCode == 404) {
        throw Exception(
          'No published update release was found.',
        );
      }

      if (response.statusCode == 403 ||
          response.statusCode == 429) {
        throw Exception(
          'Update checking is temporarily unavailable. '
          'Try again later.',
        );
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Could not check for updates. Try again later.',
        );
      }

      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception(
          'The update information is invalid.',
        );
      }

      if (decoded['draft'] == true ||
          decoded['prerelease'] == true) {
        throw Exception(
          'No stable update is available yet.',
        );
      }

      final tag = (decoded['tag_name'] ?? '').toString();

      final versionMatch = RegExp(
        r'^v?(\d+\.\d+\.\d+)(?:-(\d+))?$',
        caseSensitive: false,
      ).firstMatch(tag);

      if (versionMatch == null) {
        throw Exception(
          'The published version number is invalid.',
        );
      }

      final version = versionMatch.group(1)!;
      final buildNumber = _buildFromTag(tag);

      if (buildNumber == null) {
        throw Exception(
          'The release build number is invalid.',
        );
      }

      final assets = decoded['assets'];

      if (assets is! List || assets.isEmpty) {
        throw Exception(
          'The latest release has no APK attached yet.',
        );
      }

      final apkAssets = assets.where((item) {
        if (item is! Map<String, dynamic>) return false;

        return (item['name'] ?? '')
            .toString()
            .toLowerCase()
            .endsWith('.apk');
      }).toList();

      if (apkAssets.isEmpty) {
        throw Exception(
          'No APK was attached to the latest release.',
        );
      }

      apkAssets.sort((a, b) {
        final aName = (a['name'] ?? '')
            .toString()
            .toLowerCase();

        final bName = (b['name'] ?? '')
            .toString()
            .toLowerCase();

        final aUniversal = aName.contains('universal');
        final bUniversal = bName.contains('universal');

        if (aUniversal && !bUniversal) return -1;
        if (!aUniversal && bUniversal) return 1;

        return 0;
      });

      final selectedAsset =
          apkAssets.first as Map<String, dynamic>;

      final candidateUrl =
          (selectedAsset['browser_download_url'] ?? '')
              .toString();

      final uri = Uri.tryParse(candidateUrl);

      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'github.com') {
        throw Exception(
          'The update download link is invalid.',
        );
      }

      final apkSize =
          (selectedAsset['size'] as num?)?.toInt() ?? 0;

      if (!mounted) return;

      setState(() {
        _latestVersion = version;
        _latestBuildNumber = buildNumber;
        _downloadUrl = candidateUrl;
        _downloadBytes = apkSize;
      });
    } on SocketException {
      if (mounted) {
        setState(() {
          _updateError =
              'No internet connection. Check your connection '
              'and try again.';
        });
      }
    } on HttpException {
      if (mounted) {
        setState(() {
          _updateError =
              'The update service could not be reached.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _updateError = error
              .toString()
              .replaceFirst('Exception: ', '');
        });
      }
    } finally {
      client.close(force: true);

      if (mounted) {
        setState(() => _checkingUpdates = false);
      }

      _refreshUpdateSheet();
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return 'Size unavailable';

    final mb = bytes / (1024 * 1024);

    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }

    return '${mb.toStringAsFixed(2)} MB';
  }

  Uri _validateDownloadRedirects(
    Uri originalUri,
    HttpClientResponse response,
  ) {
    Uri currentUri = originalUri;

    for (final redirect in response.redirects) {
      final nextUri = currentUri.resolveUri(
        redirect.location,
      );

      if (nextUri.scheme != 'https' ||
          !_allowedDownloadHosts.contains(nextUri.host)) {
        throw Exception(
          'The download server is not trusted.',
        );
      }

      currentUri = nextUri;
    }

    if (currentUri.scheme != 'https' ||
        !_allowedDownloadHosts.contains(currentUri.host)) {
      throw Exception(
        'The download server is not trusted.',
      );
    }

    return currentUri;
  }

  Future<void> _downloadUpdate() async {
    final url = _downloadUrl;

    if (url == null || url.isEmpty) {
      _message('Check for updates first.');
      return;
    }

    if (_downloading) return;

    final uri = Uri.tryParse(url);

    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com') {
      _message('The APK download link is invalid.');
      return;
    }

    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _downloadedBytes = 0;
      _totalDownloadBytes = _downloadBytes ?? 0;
      _updateError = null;
    });

    _refreshUpdateSheet();

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);

    File? apkFile;

    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 40));

      request.followRedirects = true;
      request.maxRedirects = 5;

      request.headers.set(
        HttpHeaders.userAgentHeader,
        'PrimeNet-VPN',
      );

      final response = await request
          .close()
          .timeout(const Duration(seconds: 60));

      _validateDownloadRedirects(uri, response);

      if (response.statusCode != 200) {
        throw Exception(
          'APK download failed. HTTP ${response.statusCode}.',
        );
      }

      final total = response.contentLength > 0
          ? response.contentLength
          : (_downloadBytes ?? 0);

      if (mounted) {
        setState(() {
          _totalDownloadBytes = total;
        });
      }

      _refreshUpdateSheet();

      final appDirectory =
          await getApplicationSupportDirectory();

      final updateDirectory = Directory(
        '${appDirectory.path}/updates',
      );

      if (!await updateDirectory.exists()) {
        await updateDirectory.create(
          recursive: true,
        );
      }

      apkFile = File(
        '${updateDirectory.path}/primenet-update.apk',
      );

      if (await apkFile.exists()) {
        await apkFile.delete();
      }

      final sink = apkFile.openWrite();
      int received = 0;

      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;

          if (mounted) {
            setState(() {
              _downloadedBytes = received;

              if (total > 0) {
                _downloadProgress =
                    (received / total).clamp(0.0, 1.0).toDouble();
              }
            });
          }

          _refreshUpdateSheet();
        }

        await sink.flush();
      } finally {
        await sink.close();
      }

      if (received <= 0 || !await apkFile.exists()) {
        throw Exception(
          'The downloaded APK is empty.',
        );
      }

      if (total > 0 && received != total) {
        await apkFile.delete();
        apkFile = null;

        throw Exception(
          'The APK download was incomplete. Please try again.',
        );
      }

      if (mounted) {
        setState(() {
          _downloadProgress = 1;
          _downloadedBytes = received;
        });
      }

      _refreshUpdateSheet();

      final result = await _updater.invokeMethod<String>(
        'installApk',
        {
          'path': apkFile.path,
        },
      );

      if (!mounted) return;

      if (result == 'permission_required') {
        _message(
          'Allow PrimeNet VPN to install updates, then return '
          'and tap DOWNLOAD UPDATE again.',
        );
      } else if (result == 'installer_opened') {
        _message(
          'Android installer opened. Confirm the update to install it.',
        );
      } else {
        _message('Could not open Android installer.');
      }
    } on SocketException {
      if (mounted) {
        setState(() {
          _updateError =
              'Download failed. Check your internet connection.';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _updateError =
              error.message ?? 'Could not open Android installer.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _updateError = error
              .toString()
              .replaceFirst('Exception: ', '');
        });
      }
    } finally {
      client.close(force: true);

      if (mounted) {
        setState(() => _downloading = false);
      }

      _refreshUpdateSheet();
    }
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(18),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF142A47),
            Color(0xFF0D1C32),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cyan.withValues(alpha: 0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.08),
            blurRadius: 17,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = cyan,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: _card(
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 15,
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: blue.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: iconColor.withValues(alpha: 0.25),
                ),
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: cyan,
              size: 25,
            ),
          ],
        ),
      ),
    );
  }

  void _showThemeDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: cyan.withValues(alpha: 0.3),
          ),
        ),
        title: const Text(
          'App theme',
          style: TextStyle(color: Colors.white),
        ),
        content: const Row(
          children: [
            Icon(
              Icons.dark_mode_rounded,
              color: cyan,
              size: 30,
            ),
            SizedBox(width: 13),
            Expanded(
              child: Text(
                'PrimeNet uses the matching dark blue theme '
                'across the app.',
                style: TextStyle(
                  color: Colors.white70,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'OK',
              style: TextStyle(color: cyan),
            ),
          ),
        ],
      ),
    );
  }

  void _showUpdatePage() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(25),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, updateSheet) {
            _updateSheetState = updateSheet;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                25,
                20,
                MediaQuery.of(context).viewInsets.bottom + 28,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Icon(
                        Icons.drag_handle_rounded,
                        color: muted,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Update VPN',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Keep your PrimeNet VPN app up to date.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _card(
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: gold.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.workspace_premium_rounded,
                              color: gold,
                              size: 27,
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'PrimeNet VPN',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _versionLoaded
                                      ? 'v$installedVersion • Build '
                                          '$installedBuildNumber • Installed'
                                      : 'Reading installed version...',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.check_circle,
                            color: cyan,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_latestVersion != null)
                      _card(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'LATEST VERSION',
                              style: TextStyle(
                                color: cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'PrimeNet VPN v$_latestVersion',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Build ${_latestBuildNumber ?? 0}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(
                              _hasNewerVersion
                                  ? 'A new update is available!'
                                  : 'You are using the latest available version.',
                              style: TextStyle(
                                color: _hasNewerVersion ? gold : cyan,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'APK size: ${_formatSize(_downloadBytes ?? 0)}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                            if (_downloading) ...[
                              const SizedBox(height: 18),
                              LinearProgressIndicator(
                                value: _downloadProgress,
                                backgroundColor: background,
                                color: cyan,
                                minHeight: 7,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '${(_downloadProgress * 100).toStringAsFixed(0)}% '
                                '• ${_formatSize(_downloadedBytes)}'
                                '${_totalDownloadBytes > 0 ? ' / ${_formatSize(_totalDownloadBytes)}' : ''}',
                                style: const TextStyle(
                                  color: cyan,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            if (_hasNewerVersion) ...[
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: _downloading
                                      ? null
                                      : _downloadUpdate,
                                  icon: _downloading
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child:
                                              CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.download_rounded,
                                        ),
                                  label: Text(
                                    _downloading
                                        ? 'DOWNLOADING...'
                                        : 'DOWNLOAD UPDATE',
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: blue,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor:
                                        blue.withValues(alpha: 0.45),
                                    padding: const EdgeInsets.all(15),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(13),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_updateError != null) ...[
                      const SizedBox(height: 12),
                      _card(
                        child: Row(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _updateError!,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _checkingUpdates || _downloading
                            ? null
                            : _checkUpdates,
                        icon: _checkingUpdates
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: cyan,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                              ),
                        label: Text(
                          _checkingUpdates
                              ? 'CHECKING...'
                              : 'CHECK FOR UPDATES',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cyan,
                          side: const BorderSide(color: blue),
                          padding: const EdgeInsets.all(15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 13),
                    const Text(
                      'Updates download inside PrimeNet VPN. '
                      'Android will ask you to confirm installation.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      _updateSheetState = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            19,
            20,
            19,
            30,
          ),
          children: [
            const Center(
              child: Icon(
                Icons.workspace_premium_rounded,
                color: gold,
                size: 43,
              ),
            ),
            const SizedBox(height: 8),
            const Center(
              child: Text(
                'SETTINGS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 7),
            const Center(
              child: Text(
                'Manage your PrimeNet VPN application.',
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(height: 24),
            _card(
              child: Row(
                children: [
                  Container(
                    width: 53,
                    height: 53,
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: gold,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PrimeNet VPN',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Premium application settings',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.verified_rounded,
                    color: cyan,
                    size: 24,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 27),
            const _SectionHeading('GENERAL SETTINGS'),
            _settingTile(
              icon: Icons.fingerprint_rounded,
              title: 'Device ID',
              subtitle: _deviceId == 'Loading...'
                  ? 'Loading your device ID...'
                  : 'Tap to copy your unique Device ID',
              onTap: _copyDeviceId,
            ),
            const SizedBox(height: 12),
            _settingTile(
              icon: Icons.system_update_rounded,
              title: 'Update VPN',
              subtitle: 'Check for new app versions',
              onTap: _showUpdatePage,
              iconColor: gold,
            ),
            const SizedBox(height: 12),
            _settingTile(
              icon: Icons.palette_outlined,
              title: 'Theme',
              subtitle: 'PrimeNet dark blue theme',
              onTap: _showThemeDialog,
            ),
            const SizedBox(height: 12),
            _settingTile(
              icon: Icons.chat_rounded,
              title: 'Contact Owner',
              subtitle: 'Get assistance through WhatsApp',
              onTap: _contactOwner,
              iconColor: gold,
            ),
            const SizedBox(height: 28),
            const _SectionHeading('ACCOUNT ACTIVATION'),
            _card(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Color(0xFF183653),
                        child: Icon(
                          Icons.vpn_key_rounded,
                          color: cyan,
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Trial code activation',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  const Text(
                    'Enter the PRIME- trial code provided by your seller '
                    'to activate your device.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 17),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _showTrialDialog,
                      icon: const Icon(Icons.key_rounded),
                      label: const Text('ENTER TRIAL CODE'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.all(15),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 27),
            const _SectionHeading('YOUR DEVICE'),
            _card(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.phonelink_lock_rounded,
                        color: cyan,
                        size: 22,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Your Device ID',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius:
                          BorderRadius.circular(12),
                      border: Border.all(
                        color: blue.withValues(alpha: 0.3),
                      ),
                    ),
                    child: SelectableText(
                      _deviceId,
                      style: const TextStyle(
                        color: cyan,
                        fontSize: 12,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 11),
                  const Text(
                    'Your Device ID identifies this app installation. '
                    'Share it with the owner when requesting activation '
                    'or support.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _copyDeviceId,
                      icon: const Icon(
                        Icons.copy_rounded,
                        size: 17,
                      ),
                      label: const Text('COPY ID'),
                      style: TextButton.styleFrom(
                        foregroundColor: cyan,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 27),
            Center(
              child: Column(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: gold,
                    size: 27,
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'PRIMENET VPN',
                    style: TextStyle(
                      color: gold,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _versionLoaded
                        ? 'Version $installedVersion'
                        : 'Reading version...',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: 2,
        bottom: 13,
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              color: SettingsScreenColors.cyan,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: const TextStyle(
              color: SettingsScreenColors.cyan,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreenColors {
  static const Color cyan = Color(0xFF00C8FF);
}
