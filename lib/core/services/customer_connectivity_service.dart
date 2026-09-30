import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../../features/booking/data/booking_repository.dart';
import '../../features/booking/data/coupon_repository.dart';

class CustomerConnectivityService {
  CustomerConnectivityService._();
  static final CustomerConnectivityService instance = CustomerConnectivityService._();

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
      debugPrint('[CustomerConnectivity] Init warning: ');
    }
  }

  void _updateStatus(List<ConnectivityResult> results) {
    final isOnline = results.any((r) => r != ConnectivityResult.none);
    final previousStatus = isOnlineNotifier.value;
    isOnlineNotifier.value = isOnline;

    if (!isOnline) {
      _wasOffline = true;
      debugPrint('[CustomerConnectivity] Device went offline.');
    } else if (_wasOffline && previousStatus == false) {
      _wasOffline = false;
      debugPrint('[CustomerConnectivity] Back online! Syncing customer state with backend...');
      BookingRepository.instance.syncBookingsFromBackend();
      CouponRepository.instance.fetchCoupons();
    }
  }

  void dispose() {
    _subscription?.cancel();
  }
}
