
import 'dart:async';

import 'package:flutter/services.dart';

import '../models/connection_stats.dart';
import '../models/vpn_profile.dart';
import 'vpn_engine.dart';

class MethodChannelVpnEngine implements VpnEngine {
  static const MethodChannel _methods =
      MethodChannel('com.primenetvpn/vpn');

  static const EventChannel _events =
      EventChannel('com.primenetvpn/vpn_events');

  final StreamController<ConnectionStats> _controller =
      StreamController<ConnectionStats>.broadcast();

  StreamSubscription<dynamic>? _subscription;

  ConnectionStats _currentStats = const ConnectionStats();

  bool _disposed = false;
  bool _connecting = false;
  bool _disconnecting = false;

  MethodChannelVpnEngine() {
    _listenToEvents();
  }

  void _listenToEvents() {
    if (_disposed) return;

    _subscription = _events.receiveBroadcastStream().listen(
      _handleEvent,
      onError: _handleError,
      onDone: () {
        if (!_disposed &&
            _currentStats.status != VpnConnectionStatus.disconnected) {
          _publish(
            _currentStats.copyWith(
              status: VpnConnectionStatus.error,
              errorMessage: 'VPN status stream was closed.',
            ),
          );
        }
      },
    );
  }

  @override
  Stream<ConnectionStats> get statsStream => _controller.stream;

  @override
  ConnectionStats get currentStats => _currentStats;

  @override
  Future<bool> get isAvailable async {
    if (_disposed) return false;

    try {
      return await _methods.invokeMethod<bool>('isAvailable') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> connect(VpnProfile profile) async {
    if (_disposed) {
      throw const VpnEngineException('VPN engine has been disposed.');
    }

    if (_connecting || _disconnecting || _currentStats.isConnected) {
      return;
    }

    _connecting = true;

    _publish(
      _currentStats.copyWith(
        status: VpnConnectionStatus.connecting,
        server: profile.server,
        clearError: true,
      ),
    );

    try {
      if (!await isAvailable) {
        throw const VpnEngineException(
          'Native VPN engine is unavailable. Android VPN integration '
          'must be installed and registered.',
        );
      }

      await _methods.invokeMethod<void>(
        'connect',
        profile.toJson(),
      );
    } on PlatformException catch (error) {
      final message =
          error.message ?? 'Could not start VPN connection.';

      _publish(
        _currentStats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: message,
        ),
      );

      throw VpnEngineException(message);
    } on MissingPluginException {
      const message = 'Android VPN method channel is not registered.';

      _publish(
        _currentStats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: message,
        ),
      );

      throw const VpnEngineException(message);
    } catch (error) {
      if (error is VpnEngineException) {
        _publish(
          _currentStats.copyWith(
            status: VpnConnectionStatus.error,
            errorMessage: error.message,
          ),
        );
        rethrow;
      }

      _publish(
        _currentStats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: error.toString(),
        ),
      );

      rethrow;
    } finally {
      _connecting = false;
    }
  }

  @override
  Future<void> disconnect() async {
    if (_disposed) {
      throw const VpnEngineException('VPN engine has been disposed.');
    }

    if (_connecting || _disconnecting) return;

    if (_currentStats.status == VpnConnectionStatus.disconnected) {
      return;
    }

    _disconnecting = true;

    _publish(
      _currentStats.copyWith(
        status: VpnConnectionStatus.disconnecting,
        clearError: true,
      ),
    );

    try {
      await _methods.invokeMethod<void>('disconnect');
    } on PlatformException catch (error) {
      final message =
          error.message ?? 'Could not stop VPN connection.';

      _publish(
        _currentStats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: message,
        ),
      );

      throw VpnEngineException(message);
    } on MissingPluginException {
      const message = 'Android VPN method channel is not registered.';

      _publish(
        _currentStats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: message,
        ),
      );

      throw const VpnEngineException(message);
    } finally {
      _disconnecting = false;
    }
  }

  void _handleEvent(dynamic event) {
    if (_disposed || event is! Map) return;

    try {
      final data = Map<String, dynamic>.from(event);

      final statusName =
          data['status']?.toString().toLowerCase() ?? 'disconnected';

      final status = VpnConnectionStatus.values.firstWhere(
        (value) => value.name == statusName,
        orElse: () => VpnConnectionStatus.error,
      );

      _publish(
        ConnectionStats(
          status: status,
          server: data['server']?.toString() ?? '',
          latencyMs: _number(data['latencyMs'], -1),
          uploadBytesPerSecond:
              _number(data['uploadBytesPerSecond']),
          downloadBytesPerSecond:
              _number(data['downloadBytesPerSecond']),
          totalUploadedBytes:
              _number(data['totalUploadedBytes']),
          totalDownloadedBytes:
              _number(data['totalDownloadedBytes']),
          connectedSince: _date(data['connectedSince']),
          errorMessage: data['errorMessage']?.toString(),
        ),
      );
    } catch (error) {
      _handleError(error);
    }
  }

  void _handleError(Object error) {
    if (_disposed) return;

    _publish(
      _currentStats.copyWith(
        status: VpnConnectionStatus.error,
        errorMessage: error.toString(),
      ),
    );
  }

  void _publish(ConnectionStats stats) {
    if (_disposed || _controller.isClosed) return;

    _currentStats = stats;
    _controller.add(stats);
  }

  int _number(dynamic value, [int fallback = 0]) {
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  DateTime? _date(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    if (value is int) {
      // Supports both seconds and milliseconds timestamps.
      final milliseconds =
          value.abs() < 1000000000000 ? value * 1000 : value;

      return DateTime.fromMillisecondsSinceEpoch(milliseconds);
    }

    return DateTime.tryParse(value.toString());
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;

    _disposed = true;

    await _subscription?.cancel();
    _subscription = null;

    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}
