import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/widgets/fixkaro_widgets.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/features/worker/services/worker_location_service.dart';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_backend.dart';

void main() {
  group('Batch 8 Field Readiness (F4, H4, H6, H8)', () {
    testWidgets('F4: WorkerProfileView renders Request Account Deletion button and dialog', (tester) => FakeBackend().run(() async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        await FixKaroStorageService.instance.init();
        await FixKaroStorageService.instance.setString(
          WorkerApiClient.keyAccessToken, 'worker-token',
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkerProfileView(onLogout: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Delete Account'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Delete Account'), findsOneWidget);

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      expect(find.text('Delete my account'), findsOneWidget);
    }));

    testWidgets('H8: FixKaroListSkeleton is non-blocking and fits 360x640 at 1.3 text scale', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: FixKaroListSkeleton(itemCount: 3),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(FixKaroListSkeleton), findsOneWidget);
      expect(find.byType(IgnorePointer), findsWidgets);
    });

    test('H4 & H6: Location service and API token refresh hooks exist', () {
      final location = WorkerLocationService.instance;
      expect(location.startTrackingForJob, isA<Function>());
      expect(location.stopTracking, isA<Function>());

      final api = WorkerApiClient();
      expect(api.refreshToken, isNull);
    });
  });
}
