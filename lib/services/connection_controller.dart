
import 'dart:async';

import '../models/connection_stats.dart';
import '../models/vpn_profile.dart';
import 'vpn_engine.dart';

class ConnectionController {
  final VpnEngine engine;

  ConnectionStats _stats = const ConnectionStats();

  StreamSubscription<ConnectionStats>? _subscription;
  final StreamController<ConnectionStats> _controller =
      StreamController<ConnectionStats>.broadcast();

  bool _busy = false;
  bool _disposed = false;

  Completer<void>? _operationFinished;

  ConnectionController(this.engine) {
    _subscription = engine.statsStream.listen(
      _updateStats,
      onError: _handleError,
    );

    _updateStats(engine.currentStats);
  }

  ConnectionStats get currentStats => _stats;

  Stream<ConnectionStats> get statsStream => _controller.stream;

  bool get isBusy => _busy;

  bool get isConnected => _stats.isConnected;

  bool get isDisposed => _disposed;

  void _updateStats(ConnectionStats stats) {
    if (_disposed || _controller.isClosed) return;

    _stats = stats;
    _controller.add(stats);
  }

  void _handleError(Object error) {
    if (_disposed) return;

    _updateStats(
      _stats.copyWith(
        status: VpnConnectionStatus.error,
        errorMessage: error.toString(),
      ),
    );
  }

  void _beginOperation() {
    _busy = true;
    _operationFinished = Completer<void>();
  }

  void _finishOperation() {
    _busy = false;

    final completer = _operationFinished;
    _operationFinished = null;

    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> connect(VpnProfile profile) async {
    if (_disposed) {
      throw const VpnEngineException(
        'Connection controller is closed.',
      );
    }

    if (_busy || isConnected) return;

    _beginOperation();

    _updateStats(
      _stats.copyWith(
        status: VpnConnectionStatus.connecting,
        server: profile.server,
        clearError: true,
      ),
    );

    try {
      await engine.connect(profile);
    } catch (error) {
      _updateStats(
        _stats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: error.toString(),
        ),
      );

      rethrow;
    } finally {
      _finishOperation();
    }
  }

  Future<void> disconnect() async {
    if (_disposed || _busy) return;

    if (_stats.status == VpnConnectionStatus.disconnected) {
      return;
    }

    _beginOperation();

    _updateStats(
      _stats.copyWith(
        status: VpnConnectionStatus.disconnecting,
        clearError: true,
      ),
    );

    try {
      await engine.disconnect();
    } catch (error) {
      _updateStats(
        _stats.copyWith(
          status: VpnConnectionStatus.error,
          errorMessage: error.toString(),
        ),
      );

      rethrow;
    } finally {
      _finishOperation();
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;

    _disposed = true;

    await _subscription?.cancel();

    // Wait for an active connection operation to finish
    // before releasing the VPN engine.
    final activeOperation = _operationFinished;

    if (activeOperation != null) {
      await activeOperation.future;
    }

    try {
      await engine.dispose();
    } finally {
      if (!_controller.isClosed) {
        await _controller.close();
      }
    }
  }
}
