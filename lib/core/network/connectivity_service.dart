import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Abstraction over device connectivity state so it can be mocked in tests.
abstract interface class ConnectivityService {
  /// Returns `true` when at least one non-none network interface is active.
  Future<bool> get isConnected;

  /// Emits `true` when online and `false` when offline.
  Stream<bool> get onConnectivityChanged;
}

/// Concrete [ConnectivityService] backed by `connectivity_plus`.
class ConnectivityServiceImpl implements ConnectivityService {
  ConnectivityServiceImpl({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> get isConnected async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  @override
  Stream<bool> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged
        .map(_hasConnection)
        .distinct();
  }

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }
}
