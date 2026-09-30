import 'package:fixkaro_app/features/admin/presentation/admin_attendance_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_inventory_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_area_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_warranty_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('New Administrative & Operations Subsystems (Steps 38-41)', () {
    testWidgets('AdminInventoryView renders header and action button', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminInventoryView())));
      await tester.pump();

      expect(find.text('Inventory & Spare-Parts Management'), findsOneWidget);
      expect(find.text('Add Spare Part'), findsOneWidget);
    });

    testWidgets('AdminAttendanceView renders header and shift button', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminAttendanceView())));
      await tester.pump();

      expect(find.text('Worker Attendance & Shift Management'), findsOneWidget);
      expect(find.text('Add Shift Definition'), findsOneWidget);
    });

    testWidgets('AdminWarrantyView renders warranty rework desk header', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminWarrantyView())));
      await tester.pump();

      expect(find.text('Service Warranty & Rework Desk'), findsOneWidget);
    });

    testWidgets('AdminServiceAreaView renders multi-city service area header', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminServiceAreaView())));
      await tester.pump();

      expect(find.text('Multi-City Service Area Management'), findsOneWidget);
      expect(find.text('Add Operating City'), findsOneWidget);
    });
  });
}
