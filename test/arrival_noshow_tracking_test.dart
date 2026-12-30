import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/presentation/booking_tracking_sheet.dart';

void main() {
  group('Live Worker Tracking UI Tests', () {
    testWidgets(
      'BookingTrackingSheet renders loading state and map area',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: BookingTrackingSheet(
                bookingId: 'bk-test-1',
                bookingReference: 'FXK-BK-001',
                customerLatitude: 12.9352,
                customerLongitude: 77.6245,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Live Professional Tracking'), findsOneWidget);
        expect(find.text('Ref: FXK-BK-001'), findsOneWidget);
      },
    );

    testWidgets(
      'BookingTrackingSheet shows refresh and close buttons',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: BookingTrackingSheet(
                bookingId: 'bk-test-2',
                bookingReference: 'FXK-BK-002',
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'Close button dismisses the sheet',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => BookingTrackingSheet.show(
                    context,
                    bookingId: 'bk-test-close',
                    bookingReference: 'FXK-BK-003',
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        // Find close and tap it
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        // The sheet should be dismissed
        expect(find.byIcon(Icons.close_rounded), findsNothing);
      },
    );
  });

  group('BookingRepository Arrival & No-Show API Endpoints', () {
    test('cancelBooking endpoint is correctly formed', () {
      const id = 'bk-abc-123';
      final url = ApiConfig.cancelBooking(id);
      expect(url, contains('/api/v1/bookings/$id/cancel'));
    });

    test('customerWorkerNoShow endpoint is correctly formed', () {
      const id = 'bk-xyz-456';
      final url = ApiConfig.customerWorkerNoShow(id);
      expect(url, contains('/api/v1/bookings/$id/worker-no-show'));
    });

    test('workerJobArrive endpoint is correctly formed', () {
      const id = 'bk-arrive-789';
      final url = ApiConfig.workerJobArrive(id);
      expect(url, contains('/api/v1/worker/jobs/$id/arrive'));
    });

    test('workerJobNoShow endpoint is correctly formed', () {
      const id = 'bk-noshow-111';
      final url = ApiConfig.workerJobNoShow(id);
      expect(url, contains('/api/v1/worker/jobs/$id/no-show'));
    });

    test('BookingRepository has cancelBookingOnBackend method', () {
      final repo = BookingRepository.instance;
      expect(repo, isNotNull);
      // Verifying the method exists via type check
      expect(repo.cancelBookingOnBackend, isA<Function>());
    });

    test('BookingRepository has reportWorkerNoShowOnBackend method', () {
      final repo = BookingRepository.instance;
      expect(repo.reportWorkerNoShowOnBackend, isA<Function>());
    });

    test('BookingRepository has markWorkerArrivalOnBackend method', () {
      final repo = BookingRepository.instance;
      expect(repo.markWorkerArrivalOnBackend, isA<Function>());
    });

    test('BookingRepository has reportCustomerNoShowOnBackend method', () {
      final repo = BookingRepository.instance;
      expect(repo.reportCustomerNoShowOnBackend, isA<Function>());
    });
  });
}
