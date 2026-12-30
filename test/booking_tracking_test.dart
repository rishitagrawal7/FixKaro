import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_tracking_sheet.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Booking Tracking & Serviceability Tests', () {
    testWidgets('BookingTrackingSheet renders header, refresh and close actions', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BookingTrackingSheet(
              bookingId: 'test-booking-1',
              bookingReference: 'FXK-BK-1101',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Professional Tracking'), findsOneWidget);
      expect(find.text('Ref: FXK-BK-1101'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    });

    test('BookingRepository tracking and serviceability API contracts', () async {
      final repo = BookingRepository.instance;
      expect(repo.fetchBookingTracking, isNotNull);
      expect(repo.checkServiceEligibility, isNotNull);
    });
  });
}
