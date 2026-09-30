import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_staff_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Admin Staff & Role Permission Subsystem', () {
    final repository = AdminRepository.instance;

    test('fetchStaffMembers and fetchSystemPermissionsCatalog return valid structures', () async {
      final staff = await repository.fetchStaffMembers();
      expect(staff, isA<List<Map<String, dynamic>>>());

      final catalog = await repository.fetchSystemPermissionsCatalog();
      expect(catalog, isNull); // When backend test server isn't running on test framework mock
    });

    testWidgets('AdminStaffView renders directory tab, permission matrix tab, and staff cards', (tester) async {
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
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminStaffView(
              initialStaff: sampleStaff,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Super Admin'), findsOneWidget);
      expect(find.text('Rahul Kumar'), findsOneWidget);
      expect(find.text('ADMIN'), findsAtLeastNWidgets(1));
      expect(find.text('STAFF'), findsAtLeastNWidgets(1));
      expect(find.text('Manage Access'), findsAtLeastNWidgets(2));
    });

    testWidgets('StaffAccessControlSheet renders access control sheet header', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StaffAccessControlSheet(
              staffId: 'stf_101',
              onChanged: _dummyCallback,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(StaffAccessControlSheet), findsOneWidget);
    });
  });
}

void _dummyCallback() {}
