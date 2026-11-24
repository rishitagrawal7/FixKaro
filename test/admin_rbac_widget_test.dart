import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_staff_view.dart';

void main() {
  test('RBAC - computePresetPermissions returns correct sets', () {
    final superAdminPerms = computePresetPermissions('SUPER_ADMIN');
    expect(superAdminPerms.contains('*'), isTrue);

    final financePerms = computePresetPermissions('FINANCE');
    expect(financePerms.contains('payments:view'), isTrue);
    expect(financePerms.contains('reports:view'), isTrue);
    expect(financePerms.contains('workers:delete'), isFalse);

    final opsPerms = computePresetPermissions('OPS');
    expect(opsPerms.contains('bookings:create'), isTrue);
    expect(opsPerms.contains('payments:edit'), isFalse);

    final supportPerms = computePresetPermissions('SUPPORT');
    expect(supportPerms.contains('support:view'), isTrue);
    expect(supportPerms.contains('staff:edit'), isFalse);

    final contentPerms = computePresetPermissions('CONTENT');
    expect(contentPerms.contains('banners:create'), isTrue);
    expect(contentPerms.contains('bookings:delete'), isFalse);
  });

  testWidgets('StaffAccessControlSheet instantiates properly', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffAccessControlSheet(
            staffId: 'staff-test-id-123',
            onChanged: () {},
          ),
        ),
      ),
    );

    // Initial state shows loading indicator or sheet container
    expect(find.byType(StaffAccessControlSheet), findsOneWidget);
  });
}
