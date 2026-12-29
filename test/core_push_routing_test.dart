import 'package:fixkaro_app/app.dart';
import 'package:fixkaro_app/core/utils/push_route.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/features/profile/services/customer_fcm_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/services/worker_fcm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only a booking or job push names a screen to open', () {
    for (final type in ['BOOKING_UPDATE', 'JOB_ASSIGNED', 'JOB_CANCELLED', '']) {
      expect(pushBookingId({'type': type, 'id': 'b1'}), 'b1', reason: type);
    }
    for (final type in ['SUPPORT_REPLY', 'PAYOUT_PAID', 'OFFER', 'PAYMENT_REMINDER']) {
      expect(pushBookingId({'type': type, 'id': 'x1'}), isNull, reason: type);
      expect(pushBookingId({'type': type, 'bookingId': 'b1'}), 'b1', reason: type);
    }
    expect(pushBookingId({'bookingId': '  '}), isNull);
    expect(WorkerFcmService.resolveRouteForPayload({'type': 'PAYOUT_PAID', 'id': 'p1'}).target,
        WorkerNotificationTarget.earnings);
    // The other app's push (wrong role) without a job lands nowhere special
    expect(WorkerFcmService.resolveRouteForPayload({'type': 'REFUND', 'id': 'r1'}).jobId, isNull);
  });

  testWidgets('a tap while signed out stays on the current screen, in both apps', (tester) async {
    ProfileRepository.instance.isLoggedInNotifier.value = false;
    WorkerRepository.instance.isLoggedInNotifier.value = false;
    await tester.pumpWidget(MaterialApp(navigatorKey: FixKaroApp.navigatorKey, home: const Text('home')));

    await CustomerFcmService.instance.navigateToBooking('b1');
    await WorkerFcmService.instance.navigateToJob('j1');
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(FixKaroApp.navigatorKey.currentState!.canPop(), isFalse);
  });
}
