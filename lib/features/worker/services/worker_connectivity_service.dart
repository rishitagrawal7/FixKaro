import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../data/worker_repository.dart';

class WorkerConnectivityService {
  WorkerConnectivityService._();
  static final WorkerConnectivityService instance = WorkerConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _wasOffline = false;

  Future<void> initialize() async {
    try {
      final results = await _connectivity.checkConnectivity();
      _updateStatus(results);

      _subscription = _connectivity.onConnectivityChanged.listen((results) {
        _updateStatus(results);
      });
    } catch (e) {
      debugPrint('[Connectivity] Init warning: $e');
    }
  }

  void _updateStatus(List<ConnectivityResult> results) {
    final isOnline = results.any((r) => r != ConnectivityResult.none);
    final previousStatus = isOnlineNotifier.value;
    isOnlineNotifier.value = isOnline;

    if (!isOnline) {
      _wasOffline = true;
    } else if (_wasOffline && previousStatus == false) {
      // Reconnected after being offline: automatically sync & refresh data
      _wasOffline = false;
      debugPrint('[Connectivity] Back online! Syncing Worker state with backend...');
      WorkerRepository.instance.refreshTasksFromBackend();
      WorkerRepository.instance.refreshProfileFromBackend();
      WorkerRepository.instance.fetchNotificationsFromBackend();
    }
  }

  void dispose() {
    _subscription?.cancel();
  }
}
