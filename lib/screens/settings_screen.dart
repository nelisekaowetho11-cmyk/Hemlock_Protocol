import 'dart:async';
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
  static const Color background = Color(0xFF050B35);
  static const Color card = Color(0xFF07164D);
  static const Color muted = Color(0xFF8299D5);
  static const Color gold = Color(0xFFFFD43B);

  static const String panelUrl = 'https://primenet-vpn.onrender.com';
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
  String _theme = 'System';
  String _language = 'English';
  String _dns = 'Automatic';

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

  @override
  void initState() {
    super.initState();
    _loadDeviceId();
    _loadInstalledVersion();
    _loadPreferences();
  }

  bool get _hasNewerVersion {
    if (_latestVersion == null) return false;

    final comparison = _compareVersions(
      _latestVersion!,
      installedVersion,
    );

    if (comparison != 0) return comparison > 0;

    return (_latestBuildNumber ?? 0) >
        (int.tryParse(installedBuildNumber) ?? 0);
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _theme = prefs.getString('primenet_theme') ?? 'System';
      _language = prefs.getString('primenet_language') ?? 'English';
      _dns = prefs.getString('primenet_dns') ?? 'Automatic';
    });
  }

  Future<void> _savePreference(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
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

        id = 'PN-${List.generate(
          32,
          (_) => random.nextInt(16).toRadixString(16),
        ).join()}';

        await prefs.setString('primenet_device_id', id);
      }

      if (mounted) {
        setState(() => _deviceId = id!);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _deviceId = 'Unable to load Device ID');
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

  void _refreshUpdateSheet() {
    if (mounted) _updateSheetState?.call(() {});
  }

  Future<void> _copyDeviceId() async {
    if (_deviceId == 'Loading...' ||
        _deviceId == 'Unable to load Device ID') {
      _message('Device ID is not ready yet.');
      return;
    }

    await Clipboard.setData(ClipboardData(text: _deviceId));
    _message('Device ID copied successfully.');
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

  Future<void> _shareVpn() async {
    const message =
        'Connect to PrimeNet VPN. Open PrimeNet VPN on your device '
        'and activate your account using your trial code.';

    await Clipboard.setData(const ClipboardData(text: message));
    _message('PrimeNet VPN sharing information copied.');
  }

  Future<Map<String, dynamic>> _sendTrialCode(String code) async {
    if (_deviceId == 'Loading...' ||
        _deviceId.isEmpty ||
        _deviceId == 'Unable to load Device ID') {
      throw Exception('Device ID is not ready. Please try again.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final request = await client
          .postUrl(
            Uri.parse('$panelUrl/api/client/trial/activate'),
          )
          .timeout(const Duration(seconds: 25));

      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set('X-Device-Id', _deviceId);
      request.headers.set('X-Device-Platform', 'Android');

      request.write(jsonEncode({
        'trial_code': code.trim().toUpperCase(),
        'device_id': _deviceId,
      }));

      final response = await request
          .close()
          .timeout(const Duration(seconds: 25));

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      Map<String, dynamic> data = {};

      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        throw Exception(
          'The panel returned an invalid response '
          '(HTTP ${response.statusCode}).',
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
              side: BorderSide(color: cyan.withValues(alpha: 0.5)),
            ),
            title: const Row(
              children: [
                Icon(Icons.vpn_key_rounded, color: cyan),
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
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(
                    color: Colors.white,
                    letterSpacing: 1,
                  ),
                  decoration: InputDecoration(
                    hintText: 'PRIME-XXXXXXXX',
                    hintStyle: const TextStyle(color: muted),
                    filled: true,
                    fillColor: background,
                    prefixIcon: const Icon(Icons.key, color: cyan),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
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
                  const CircularProgressIndicator(color: gold),
                  const SizedBox(height: 10),
                  const Text(
                    'Contacting PrimeNet panel...',
                    style: TextStyle(color: muted, fontSize: 12),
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
                        final code =
                            controller.text.trim().toUpperCase();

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
                          final result = await _sendTrialCode(code);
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

                          if (!mounted || !dialogContext.mounted) {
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

    return int.tryParse(match.group(4) ?? match.group(3)!);
  }

  Future<void> _checkUpdates() async {
    if (_checkingUpdates) return;

    if (!_versionLoaded) {
      await _loadInstalledVersion();
      if (!_versionLoaded) {
        setState(() {
          _updateError = 'Could not read the installed app version.';
        });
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

      request.headers.set(HttpHeaders.userAgentHeader, 'PrimeNet-VPN');
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      request.headers.set('Cache-Control', 'no-cache');

      final response = await request
          .close()
          .timeout(const Duration(seconds: 25));

      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 25));

      if (response.statusCode == 404) {
        throw Exception('No published update release was found.');
      }

      if (response.statusCode == 403 ||
          response.statusCode == 429) {
        throw Exception(
          'Update checking is temporarily unavailable. Try again later.',
        );
      }

      if (response.statusCode != 200) {
        throw Exception('Could not check for updates.');
      }

      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('The update information is invalid.');
      }

      if (decoded['draft'] == true ||
          decoded['prerelease'] == true) {
        throw Exception('No stable update is available yet.');
      }

      final tag = (decoded['tag_name'] ?? '').toString();

      final versionMatch = RegExp(
        r'^v?(\d+\.\d+\.\d+)(?:-(\d+))?$',
        caseSensitive: false,
      ).firstMatch(tag);

      if (versionMatch == null) {
        throw Exception('The published version number is invalid.');
      }

      final version = versionMatch.group(1)!;
      final buildNumber = _buildFromTag(tag);

      if (buildNumber == null) {
        throw Exception('The release build number is invalid.');
      }

      final assets = decoded['assets'];

      if (assets is! List || assets.isEmpty) {
        throw Exception('The latest release has no APK attached.');
      }

      final apkAssets = assets.where((item) {
        if (item is! Map<String, dynamic>) return false;
        return (item['name'] ?? '')
            .toString()
            .toLowerCase()
            .endsWith('.apk');
      }).toList();

      if (apkAssets.isEmpty) {
        throw Exception('No APK was attached to the latest release.');
      }

      apkAssets.sort((a, b) {
        final aName = (a['name'] ?? '').toString().toLowerCase();
        final bName = (b['name'] ?? '').toString().toLowerCase();

        final aUniversal = aName.contains('universal');
        final bUniversal = bName.contains('universal');

        if (aUniversal && !bUniversal) return -1;
        if (!aUniversal && bUniversal) return 1;
        return 0;
      });

      final selected = apkAssets.first as Map<String, dynamic>;
      final candidateUrl =
          (selected['browser_download_url'] ?? '').toString();

      final uri = Uri.tryParse(candidateUrl);

      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'github.com') {
        throw Exception('The update download link is invalid.');
      }

      if (!mounted) return;

      setState(() {
        _latestVersion = version;
        _latestBuildNumber = buildNumber;
        _downloadUrl = candidateUrl;
        _downloadBytes =
            (selected['size'] as num?)?.toInt() ?? 0;
      });
    } on SocketException {
      if (mounted) {
        setState(() {
          _updateError =
              'No internet connection. Check your connection and try again.';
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
      final nextUri = currentUri.resolveUri(redirect.location);

      if (nextUri.scheme != 'https' ||
          !_allowedDownloadHosts.contains(nextUri.host)) {
        throw Exception('The download server is not trusted.');
      }

      currentUri = nextUri;
    }

    if (currentUri.scheme != 'https' ||
        !_allowedDownloadHosts.contains(currentUri.host)) {
      throw Exception('The download server is not trusted.');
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
      request.headers.set(HttpHeaders.userAgentHeader, 'PrimeNet-VPN');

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
        setState(() => _totalDownloadBytes = total);
      }

      final appDirectory = await getApplicationSupportDirectory();
      final updateDirectory =
          Directory('${appDirectory.path}/updates');

      if (!await updateDirectory.exists()) {
        await updateDirectory.create(recursive: true);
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
        throw Exception('The downloaded APK is empty.');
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
        {'path': apkFile.path},
      );

      if (!mounted) return;

      if (result == 'permission_required') {
        _message(
          'Allow PrimeNet VPN to install updates, then return and try again.',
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

  void _showUpdatePage() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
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
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 22),
                    _panel(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.workspace_premium_rounded,
                            color: gold,
                            size: 35,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'PrimeNet VPN',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  _versionLoaded
                                      ? 'v$installedVersion • Build $installedBuildNumber'
                                      : 'Reading installed version...',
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
                    if (_latestVersion != null) ...[
                      const SizedBox(height: 14),
                      _panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'LATEST VERSION',
                              style: TextStyle(
                                color: cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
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
                                  onPressed:
                                      _downloading ? null : _downloadUpdate,
                                  icon: const Icon(Icons.download_rounded),
                                  label: Text(
                                    _downloading
                                        ? 'DOWNLOADING...'
                                        : 'DOWNLOAD UPDATE',
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: blue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.all(15),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_updateError != null) ...[
                      const SizedBox(height: 12),
                      _panel(
                        child: Text(
                          _updateError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed:
                            _checkingUpdates || _downloading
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
                            : const Icon(Icons.refresh_rounded),
                        label: Text(
                          _checkingUpdates
                              ? 'CHECKING...'
                              : 'CHECK FOR UPDATES',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cyan,
                          side: const BorderSide(color: blue),
                          padding: const EdgeInsets.all(15),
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
    ).whenComplete(() => _updateSheetState = null);
  }

  void _showChoiceDialog({
    required String title,
    required String current,
    required List<String> choices,
    required String preferenceKey,
    required ValueChanged<String> onSelected,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: cyan.withValues(alpha: 0.35)),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: choices.map((choice) {
            return RadioListTile<String>(
              value: choice,
              groupValue: current,
              activeColor: cyan,
              title: Text(
                choice,
                style: const TextStyle(color: Colors.white),
              ),
              onChanged: (value) async {
                if (value == null) return;
                await _savePreference(preferenceKey, value);
                if (!mounted) return;
                onSelected(value);
                Navigator.pop(dialogContext);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showThemeDialog() {
    _showChoiceDialog(
      title: 'Theme',
      current: _theme,
      choices: const ['System', 'Dark'],
      preferenceKey: 'primenet_theme',
      onSelected: (value) {
        setState(() => _theme = value);
      },
    );
  }

  void _showLanguageDialog() {
    _showChoiceDialog(
      title: 'Language',
      current: _language,
      choices: const ['English'],
      preferenceKey: 'primenet_language',
      onSelected: (value) {
        setState(() => _language = value);
      },
    );
  }

  void _showDnsDialog() {
    _showChoiceDialog(
      title: 'DNS',
      current: _dns,
      choices: const [
        'Automatic',
        'Cloudflare',
        'Google',
      ],
      preferenceKey: 'primenet_dns',
      onSelected: (value) {
        setState(() => _dns = value);
        _message(
          'DNS preference saved. It takes effect when the VPN '
          'connection uses this app preference.',
        );
      },
    );
  }

  void _showSpeedTest() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const _PrimeNetSpeedTestPage(),
      ),
    );
  }

  Widget _panel({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: card.withValues(alpha: 0.83),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: blue.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: blue.withValues(alpha: 0.13),
            blurRadius: 18,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        left: 8,
        top: 22,
        bottom: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              color: cyan,
              borderRadius: BorderRadius.circular(5),
              boxShadow: [
                BoxShadow(
                  color: cyan.withValues(alpha: 0.6),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: cyan,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = cyan,
    bool separated = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        decoration: BoxDecoration(
          border: separated
              ? Border(
                  bottom: BorderSide(
                    color: blue.withValues(alpha: 0.28),
                  ),
                )
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: blue.withValues(alpha: 0.09),
                border: Border.all(
                  color: blue.withValues(alpha: 0.45),
                ),
                boxShadow: [
                  BoxShadow(
                    color: blue.withValues(alpha: 0.12),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: 25,
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: cyan,
              size: 27,
            ),
          ],
        ),
      ),
    );
  }

  Widget _singleSetting({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return _panel(
      padding: EdgeInsets.zero,
      child: _settingRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
      ),
    );
  }

  Widget _activationCard() {
    return _panel(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(
                backgroundColor: Color(0xFF123A79),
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
              icon: const Icon(Icons.vpn_key_rounded),
              label: const Text('ENTER TRIAL CODE'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF075BFF),
                foregroundColor: Colors.white,
                elevation: 8,
                shadowColor: blue.withValues(alpha: 0.5),
                padding: const EdgeInsets.all(15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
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
    return Scaffold(
      backgroundColor: background,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.12,
                child: CustomPaint(
                  painter: _GlowPatternPainter(),
                ),
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(21, 20, 21, 30),
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 10, bottom: 3),
                  child: Text(
                    'Settings',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 31,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),

                _section('Account & Device'),
                _singleSetting(
                  icon: Icons.phone_android_rounded,
                  title: 'Device ID',
                  subtitle: _deviceId,
                  onTap: _copyDeviceId,
                ),

                _section('Theme'),
                _panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 4,
                  ),
                  child: InkWell(
                    onTap: _showThemeDialog,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _theme,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.check_rounded,
                          color: blue,
                          size: 29,
                        ),
                      ],
                    ),
                  ),
                ),

                _section('Language'),
                _singleSetting(
                  icon: Icons.language_rounded,
                  title: 'Language',
                  subtitle: _language,
                  onTap: _showLanguageDialog,
                ),

                _section('Connection'),
                _panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _settingRow(
                        icon: Icons.whatsapp,
                        title: 'Contact Owner',
                        subtitle: 'Get assistance through WhatsApp',
                        iconColor: gold,
                        onTap: _contactOwner,
                        separated: true,
                      ),
                      _settingRow(
                        icon: Icons.system_update_alt_rounded,
                        title: 'Update VPN',
                        subtitle: 'Check for new app versions',
                        iconColor: gold,
                        onTap: _showUpdatePage,
                        separated: true,
                      ),
                      _settingRow(
                        icon: Icons.wifi_rounded,
                        title: 'Share VPN',
                        subtitle: 'Wi-Fi Direct or phone hotspot',
                        onTap: _shareVpn,
                      ),
                    ],
                  ),
                ),

                _section('Network'),
                _singleSetting(
                  icon: Icons.language_rounded,
                  title: 'DNS',
                  subtitle: _dns,
                  onTap: _showDnsDialog,
                ),

                _section('Tools'),
                _singleSetting(
                  icon: Icons.speed_rounded,
                  title: 'Speed test',
                  subtitle: 'Measure your internet speed in Mbps',
                  onTap: _showSpeedTest,
                ),

                _section('Account Activation'),
                _activationCard(),

                _section('Your Device'),
                _panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: blue.withValues(alpha: 0.4),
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

                const SizedBox(height: 28),
                Column(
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimeNetSpeedTestPage extends StatefulWidget {
  const _PrimeNetSpeedTestPage();

  @override
  State<_PrimeNetSpeedTestPage> createState() =>
      _PrimeNetSpeedTestPageState();
}

class _PrimeNetSpeedTestPageState
    extends State<_PrimeNetSpeedTestPage> {
  static const Color blue = Color(0xFF168CFF);
  static const Color cyan = Color(0xFF00C8FF);
  static const Color background = Color(0xFF050B35);
  static const Color muted = Color(0xFF8299D5);

  static const String _downloadEndpoint =
      'https://speed.cloudflare.com/__down?bytes=10000000';

  bool _testing = false;
  bool _finished = false;
  bool _cancelRequested = false;

  double _speedMbps = 0;
  double _progress = 0;
  String _status = 'Ready to test your internet speed';
  String _resultLabel = 'DOWNLOAD';

  HttpClient? _client;

  Future<void> _startTest() async {
    if (_testing) return;

    setState(() {
      _testing = true;
      _finished = false;
      _cancelRequested = false;
      _speedMbps = 0;
      _progress = 0;
      _status = 'Connecting to speed test server...';
      _resultLabel = 'DOWNLOAD';
    });

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    _client = client;

    try {
      final uri = Uri.parse(
        'https://speed.cloudflare.com/__down?bytes=10000000'
        '&test=${DateTime.now().microsecondsSinceEpoch}',
      );

      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 25));

      request.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-cache',
      );

      final response = await request
          .close()
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) {
        throw Exception(
          'Speed test server returned HTTP ${response.statusCode}.',
        );
      }

      final stopwatch = Stopwatch()..start();
      int received = 0;
      double bestSpeed = 0;
      int lastBytes = 0;
      int lastMicros = 0;

      if (mounted) {
        setState(() {
          _status = 'Measuring download speed...';
        });
      }

      await for (final chunk in response) {
        if (_cancelRequested) {
          throw Exception('Speed test cancelled.');
        }

        received += chunk.length;

        final elapsedMicros = stopwatch.elapsedMicroseconds;

        if (elapsedMicros > lastMicros) {
          final intervalBytes = received - lastBytes;
          final intervalSeconds =
              (elapsedMicros - lastMicros) / 1000000;

          if (intervalSeconds > 0 && intervalBytes > 0) {
            final currentSpeed =
                (intervalBytes * 8) / intervalSeconds / 1000000;

            bestSpeed = currentSpeed;
          }

          lastBytes = received;
          lastMicros = elapsedMicros;
        }

        final elapsedSeconds =
            stopwatch.elapsedMicroseconds / 1000000;

        final averageSpeed = elapsedSeconds > 0
            ? (received * 8) / elapsedSeconds / 1000000
            : 0.0;

        if (mounted) {
          setState(() {
            _speedMbps = averageSpeed;
            _progress = (received / 10000000)
                .clamp(0.0, 1.0)
                .toDouble();
          });
        }
      }

      stopwatch.stop();

      if (_cancelRequested) {
        throw Exception('Speed test cancelled.');
      }

      if (received <= 0 || stopwatch.elapsedMicroseconds <= 0) {
        throw Exception('No download data was received.');
      }

      final finalSpeed = (received * 8) /
          (stopwatch.elapsedMicroseconds / 1000000) /
          1000000;

      if (!mounted) return;

      setState(() {
        _speedMbps = finalSpeed;
        _progress = 1;
        _testing = false;
        _finished = true;
        _status = 'Speed test completed';
        _resultLabel = 'DOWNLOAD SPEED';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _testing = false;
        _finished = false;
        _status = error
            .toString()
            .replaceFirst('Exception: ', '');
      });
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  void _cancelTest() {
    _cancelRequested = true;
    _client?.close(force: true);

    if (mounted) {
      setState(() {
        _testing = false;
        _status = 'Speed test cancelled';
      });
    }
  }

  String _displaySpeed(double speed) {
    if (!speed.isFinite || speed < 0) return '0.00';
    if (speed >= 1000) return speed.toStringAsFixed(0);
    if (speed >= 100) return speed.toStringAsFixed(1);
    return speed.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _cancelRequested = true;
    _client?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        iconTheme: const IconThemeData(color: cyan),
        title: const Text(
          'Speed test',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.12,
                child: CustomPaint(
                  painter: _GlowPatternPainter(),
                ),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'PRIMENET SPEED TEST',
                    style: TextStyle(
                      color: cyan,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 35),
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: _testing ? _progress : 0,
                            strokeWidth: 7,
                            backgroundColor: blue.withValues(alpha: 0.18),
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(cyan),
                            strokeCap: StrokeCap.round,
                          ),
                        ),
                        Container(
                          width: 226,
                          height: 226,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF07164D),
                            border: Border.all(
                              color: blue.withValues(alpha: 0.65),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: blue.withValues(alpha: 0.23),
                                blurRadius: 30,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_testing || _finished) ...[
                                Text(
                                  _displaySpeed(_speedMbps),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 39,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Mbps',
                                  style: TextStyle(
                                    color: cyan,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _resultLabel,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 10,
                                    letterSpacing: 1.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ] else ...[
                                const Icon(
                                  Icons.speed_rounded,
                                  color: cyan,
                                  size: 38,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'START',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    _status,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: 220,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _testing ? _cancelTest : _startTest,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: blue,
                        foregroundColor: Colors.white,
                        elevation: 9,
                        shadowColor: blue.withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: Text(
                        _testing
                            ? 'CANCEL TEST'
                            : _finished
                                ? 'TEST AGAIN'
                                : 'START',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 25),
                  const Text(
                    'Download speed is measured using your current '
                    'internet connection.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
                      height: 1.5,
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

class _GlowPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF168CFF).withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;

    const spacing = 23.0;

    for (double y = 8; y < size.height; y += spacing) {
      for (double x = 8; x < size.width; x += spacing) {
        canvas.drawCircle(
          Offset(x, y),
          1.1,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
