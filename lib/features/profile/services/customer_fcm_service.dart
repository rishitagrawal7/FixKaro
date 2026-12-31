import '../data/profile_repository.dart';
import '../../../core/utils/push_route.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../../../app.dart';
import '../../../core/widgets/legal_consent.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/presentation/active_booking_tracking_screen.dart';

@pragma('vm:entry-point')
Future<void> _customerFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('[CUSTOMER-FCM-BG] Background notification received: ${message.messageId} - ${message.data}');
}

class CustomerFcmService {
  CustomerFcmService._();
  static final CustomerFcmService instance = CustomerFcmService._();

  // Read on use, so tap routing works (and can be tested) before Firebase is up
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  bool _listening = false;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _messageOpenedSub;

  Future<void> initialize() async {
    try {
      // 1. Request notification permissions
      // PV-04: say why before the system prompt; never prompt when the person said "Not now"
      final current = await _fcm.getNotificationSettings();
      final mayAsk = current.authorizationStatus != AuthorizationStatus.notDetermined ||
          await explainPermission(PermissionReason.notifications);
      final settings = mayAsk
          ? await _fcm.requestPermission(
              alert: true,
              announcement: false,
              badge: true,
              carPlay: false,
              criticalAlert: false,
              provisional: false,
              sound: true,
            )
          : current;

      debugPrint('[CUSTOMER-FCM] Permission status: ${settings.authorizationStatus}');

      // Listeners are attached once; the token is sent again after every sign-in
      if (!_listening) {
        _listening = true;
        // 2. Register background handler
        FirebaseMessaging.onBackgroundMessage(_customerFirebaseMessagingBackgroundHandler);

        // 3. Register foreground handler
        _foregroundSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          debugPrint('[CUSTOMER-FCM-FG] Message received: ${message.notification?.title} - ${message.data}');
          _handleIncomingMessage(message);
        });

        // 4. Handle notification tap when app opened from background
        _messageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          debugPrint('[CUSTOMER-FCM-TAP-BG] App opened from notification: ${message.data}');
          _handleNotificationTap(message);
        });

        // 5. Handle notification tap when app launched from terminated state
        final initialMessage = await _fcm.getInitialMessage();
        if (initialMessage != null) {
          debugPrint('[CUSTOMER-FCM-TAP-TERM] App launched from notification: ${initialMessage.data}');
          _handleNotificationTap(initialMessage);
        }
      }

      // 6. Retrieve initial token & sync with backend
      final token = await _fcm.getToken();
      if (token != null && token.isNotEmpty) {
        debugPrint('[CUSTOMER-FCM] Token retrieved.');
        await registerTokenWithBackend(token);
      }

      // 7. Token refresh listener
      _tokenRefreshSub ??= _fcm.onTokenRefresh.listen((newToken) async {
        debugPrint('[CUSTOMER-FCM] Token refreshed.');
        await registerTokenWithBackend(newToken);
      });
    } catch (e) {
      debugPrint('[CUSTOMER-FCM] Initialization notice (expected in environments without Google Play): $e');
    }
  }

  Future<void> registerTokenWithBackend(String token) async {
    try {
      await ApiClient().post(
        ApiConfig.customerFcmToken,
        body: {'token': token},
      );
      debugPrint('[CUSTOMER-FCM] Successfully registered token with backend.');
    } catch (e) {
      debugPrint('[CUSTOMER-FCM] Register token with backend notice: $e');
    }
  }

  Future<void> deregisterTokenWithBackend() async {
    try {
      await _fcm.deleteToken();
    } catch (_) {}
    try {
      final client = ApiClient();
      await client.delete(ApiConfig.customerFcmToken);
      debugPrint('[CUSTOMER-FCM] Successfully deregistered token from backend.');
    } catch (e) {
      debugPrint('[CUSTOMER-FCM] Deregister token notice: $e');
    }
  }

  void _handleIncomingMessage(RemoteMessage message) {
    // Refresh customer bookings in foreground so UI stays synchronized
    BookingRepository.instance.syncBookingsFromBackend();
    showForegroundBanner(message);
  }

  /// Android shows nothing for a push while the app is open, so show it here.
  @visibleForTesting
  void showForegroundBanner(RemoteMessage message) {
    final context = FixKaroApp.navigatorKey.currentContext;
    if (context == null) return;
    final text = [message.notification?.title, message.notification?.body]
        .where((part) => part != null && part.isNotEmpty)
        .join('\n');
    if (text.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      key: const Key('push_banner'),
      content: Text(text),
      duration: const Duration(seconds: 8),
    ));
  }

  void _handleNotificationTap(RemoteMessage message) {
    final bookingId = pushBookingId(message.data);
    // Anything else (an offer, a support reply, a payout) leaves the person on the screen they are on
    if (bookingId == null) return;
    navigateToBooking(bookingId);
  }

  Future<void> navigateToBooking(String bookingId) async {
    // A tap that launched the app arrives before its first screen exists
    for (var i = 0; i < 50 && FixKaroApp.navigatorKey.currentState == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final navState = FixKaroApp.navigatorKey.currentState;
    if (navState == null) {
      debugPrint('[CUSTOMER-FCM] Navigator state not ready for booking $bookingId');
      return;
    }

    // A tap left over from before signing out must not open a booking
    if (!ProfileRepository.instance.isLoggedInNotifier.value) return;

    navState.push(
      MaterialPageRoute(
        builder: (_) => ActiveBookingTrackingScreen(bookingId: bookingId),
      ),
    );
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _foregroundSub?.cancel();
    _messageOpenedSub?.cancel();
  }
}
