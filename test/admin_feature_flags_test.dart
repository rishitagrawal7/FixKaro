import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/config/admin_feature_flags.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AdminFeatureFlags.instance.resetToDefaults();
    AdminRepository.instance.currentAdminNotifier.value = const AdminUser(
      id: 'adm-1',
      name: 'Pilot Admin',
      email: 'admin@fixkaro.com',
      role: 'SUPER_ADMIN',
    );
  });

  tearDown(() {
    AdminFeatureFlags.instance.resetToDefaults();
  });

  test('Non-critical admin module flags default to false (OFF)', () {
    final snapshot = AdminFeatureFlags.instance.snapshot;
    expect(snapshot, isNotEmpty);
    for (final entry in snapshot.entries) {
      expect(entry.value, isFalse, reason: '${entry.key} must default OFF');
    }
  });

  testWidgets('AdminShell hides non-critical modules in sidebar by default and shows pilot-critical ones',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: AdminShell()));
    await tester.pumpAndSettle();

    // Pilot-critical modules are visible
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Live Bookings'), findsOneWidget);
    expect(find.text('Workers'), findsOneWidget);

    // Non-critical B16/B17 modules are hidden by default (flag OFF)
    expect(find.text('CMS & SEO'), findsNothing);
    expect(find.text('Device Integrity'), findsNothing);
    expect(find.text('Checkout & Booking Rules'), findsNothing);
    expect(find.text('Discovery & Robots'), findsNothing);
  });

  testWidgets('Enabling runtime flag reveals the gated module in AdminShell sidebar',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    AdminFeatureFlags.instance.setFlag('admin_module_b16_advanced', true);

    await tester.pumpWidget(const MaterialApp(home: AdminShell()));
    await tester.pumpAndSettle();

    expect(find.text('CMS & SEO'), findsOneWidget);
    // B17 remains hidden
    expect(find.text('Discovery & Robots'), findsNothing);
  });
}
