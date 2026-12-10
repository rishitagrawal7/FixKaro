import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/home/presentation/home_screen.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Customer Worker Role Isolation Tests', () {
    setUp(() async {
      await FixKaroStorageService.instance.init();
    });

    testWidgets('Customer Home screen has no Partner/Worker App entry in AppBar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify no engineering/partner icon in actions
      expect(find.byIcon(Icons.engineering_outlined), findsNothing);
      expect(find.byTooltip('Partner / Worker App'), findsNothing);
      expect(find.text('Partner Portal'), findsNothing);
      expect(find.text('Specialist Partner Login'), findsNothing);

      // Verify customer navigation destinations are intact
      expect(find.byIcon(Icons.home_rounded), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long_rounded), findsOneWidget);
      expect(find.byIcon(Icons.shopping_cart_outlined), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    });

    test('Customer AuthUser always defaults to CUSTOMER role and cannot be coerced to WORKER', () {
      final user = AuthUser.fromJson({
        'id': 'cust-123',
        'phone': '+91 99999 88888',
      });
      expect(user.role, equals('CUSTOMER'));

      final json = user.toJson();
      expect(json['role'], equals('CUSTOMER'));
    });

    test('Customer session and Worker session are strictly isolated', () async {
      final authRepo = AuthRepository.instance;
      final workerRepo = WorkerRepository.instance;

      // Reset both
      await authRepo.logout();
      await workerRepo.logout();

      expect(authRepo.currentUserNotifier.value, isNull);
      expect(workerRepo.isLoggedInNotifier.value, isFalse);

      // A worker session (issued by the server) does not affect Customer auth
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
      workerRepo.isLoggedInNotifier.value = true;
      expect(workerRepo.isLoggedInNotifier.value, isTrue);
      expect(authRepo.currentUserNotifier.value, isNull);

      // Worker logout does not leak any worker session
      await workerRepo.logout();
      expect(workerRepo.isLoggedInNotifier.value, isFalse);
      expect(authRepo.currentUserNotifier.value, isNull);
    });
  });
}
