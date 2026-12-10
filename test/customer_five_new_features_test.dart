import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/presentation/trust_worker_verification_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Customer 5 New Features Unit & Widget Tests', () {
    test('BookingRepository worker verification safe public data and reporting', () async {
      final repo = BookingRepository.instance;
      await expectLater(
        () => repo.verifyAssignedWorker('worker-test-1'),
        throwsException,
      );

      await repo.reportSuspiciousWorker(
        'worker-test-1',
        reason: 'UNPROFESSIONAL',
        description: 'Demanded cash payment outside app',
      );
    });

    testWidgets('TrustWorkerVerificationScreen displays safe error state when offline', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrustWorkerVerificationScreen(workerId: 'worker-pro-99'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Professional Verification'), findsOneWidget);
      expect(find.textContaining('Ramesh Kumar'), findsNothing);
    });
  });
}
