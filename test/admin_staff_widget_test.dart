import 'package:fixkaro_app/features/admin/presentation/admin_staff_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleStaff = [
    {
      'id': 'stf_101',
      'userId': 'usr_admin_1',
      'fullName': 'Super Admin',
      'department': 'Executive',
      'phone': '+919525119767',
      'email': 'admin@fixkaro.com',
      'role': 'ADMIN',
      'isActive': true,
      'permissions': ['*'],
    },
    {
      'id': 'stf_102',
      'userId': 'usr_staff_2',
      'fullName': 'Rahul Kumar',
      'department': 'Operations',
      'phone': '+919876543210',
      'email': 'rahul@fixkaro.com',
      'role': 'STAFF',
      'isActive': true,
      'permissions': ['bookings:view', 'customers:view'],
    },
    {
      'id': 'stf_103',
      'userId': 'usr_ops_3',
      'fullName': 'Priya Singh',
      'department': 'Ops',
      'phone': '+917788991122',
      'email': 'priya@fixkaro.com',
      'role': 'OPS',
      'isActive': false,
      'permissions': ['bookings:view'],
    },
  ];

  group('AdminStaffView — directory & actions', () {
    testWidgets('renders staff directory with cards, search bar, and force logout buttons', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 900,
              child: AdminStaffView(initialStaff: sampleStaff),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Super Admin'), findsAtLeastNWidgets(1));
      expect(find.text('Manage Access'), findsAtLeastNWidgets(1));
      expect(find.byTooltip('Force Logout'), findsAtLeastNWidgets(1));
      expect(find.byType(TextField), findsAtLeastNWidgets(1));
    });

    testWidgets('tabs exist: Staff Directory, Permission Matrix, Roles & Custom', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminStaffView(initialStaff: sampleStaff),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Staff Directory'), findsAtLeastNWidgets(1));
      expect(find.text('Permission Matrix'), findsAtLeastNWidgets(1));
      expect(find.text('Roles & Custom'), findsAtLeastNWidgets(1));
    });

    testWidgets('search filters staff by name', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 900,
              child: AdminStaffView(initialStaff: sampleStaff),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Super');
      await tester.pumpAndSettle();

      expect(find.text('Super Admin'), findsAtLeastNWidgets(1));
    });

    testWidgets('pagination: 25 items paginates at 20 per page', (tester) async {
      final manyStaff = List.generate(
        25,
        (i) => {
          'id': 'stf_$i',
          'userId': 'usr_$i',
          'fullName': 'Staff Member $i',
          'department': 'Operations',
          'phone': '+9191000000${i.toString().padLeft(2, '0')}',
          'email': 'staff$i@fixkaro.com',
          'role': 'OPS',
          'isActive': true,
          'permissions': ['bookings:view'],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 900,
              child: AdminStaffView(initialStaff: manyStaff),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Showing 1-20 of 25 accounts'), findsOneWidget);
      expect(find.text('Page 1 of 2'), findsOneWidget);

      // Navigate to next page
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Showing 21-25 of 25 accounts'), findsOneWidget);
      expect(find.text('Page 2 of 2'), findsOneWidget);
    });

    testWidgets('bulk select triggers bulk disable action bar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 900,
              child: AdminStaffView(initialStaff: sampleStaff),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap first staff checkbox
      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsAtLeastNWidgets(1));
      await tester.tap(checkboxes.first);
      await tester.pumpAndSettle();

      expect(find.text('1 accounts selected'), findsOneWidget);
      expect(find.text('Bulk Disable (Soft)'), findsOneWidget);
    });
  });

  group('resolveRoleLabel — actual role name resolution', () {
    final mockRolesList = [
      {'id': 'role_dispatch_mgr', 'name': 'DISPATCH_MANAGER'},
      {'id': 'role_quality_auditor', 'name': 'QUALITY_AUDITOR'},
    ];

    test('resolves custom role ID or name from roles list', () {
      expect(resolveRoleLabel('role_dispatch_mgr', mockRolesList), equals('DISPATCH_MANAGER'));
      expect(resolveRoleLabel('DISPATCH_MANAGER', mockRolesList), equals('DISPATCH_MANAGER'));
    });

    test('preserves preset roles', () {
      for (final r in ['SUPER_ADMIN', 'ADMIN', 'FINANCE', 'OPS', 'SUPPORT', 'CONTENT', 'STAFF']) {
        expect(resolveRoleLabel(r, mockRolesList), equals(r));
      }
    });

    test('strips legacy STAFFROLE_ prefix to show actual role name', () {
      expect(resolveRoleLabel('STAFFROLE_REGIONAL_HEAD', mockRolesList), equals('REGIONAL_HEAD'));
    });

    test('falls back to custom role label when unknown, never forcing STAFF', () {
      expect(resolveRoleLabel('CUSTOM_TEAM_LEAD', mockRolesList), equals('CUSTOM_TEAM_LEAD'));
      expect(resolveRoleLabel('', mockRolesList), equals('Unknown'));
    });
  });

  group('buildRoleDropdownItems — deduplication and safety', () {
    test('all items have unique values', () {
      final items = buildRoleDropdownItems('OPS', includeSuperAdmin: true);
      final values = items.map((i) => i.value).toList();
      expect(values.toSet().length, equals(values.length));
    });

    test('current custom role value is included without crash', () {
      final items = buildRoleDropdownItems('DISPATCH_LEAD', includeSuperAdmin: false);
      expect(items.any((i) => i.value == 'DISPATCH_LEAD'), isTrue);
    });
  });

  group('StaffAccessControlSheet — narrow width & layout resilience', () {
    testWidgets('pumps StaffAccessControlSheet at narrow width (800x800) without RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(800, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockDetail = {
        'id': 'stf_test_1',
        'userId': 'usr_test_1',
        'fullName': 'Rishit Super Admin Long Name Testing Layout Resilience',
        'department': 'Platform Engineering',
        'phone': '+919109048346',
        'email': 'rishit@fixkaro.com',
        'role': 'SUPER_ADMIN',
        'isActive': true,
        'permissions': ['bookings:view', 'bookings:edit', 'services:view'],
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StaffAccessControlSheet(
              staffId: 'stf_test_1',
              initialStaffDetail: mockDetail,
              onChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check header items rendered cleanly
      expect(find.text('Login History'), findsOneWidget);
      expect(find.text('Force Logout'), findsOneWidget);
      expect(find.text('Disable'), findsOneWidget);

      // Check sticky module column rendered
      expect(find.text('MODULE'), findsOneWidget);

      // Check action columns rendered (including REVEAL PII)
      expect(find.text('REVEAL PII'), findsOneWidget);
      expect(find.text('VIEW'), findsOneWidget);
    });
  });
}
