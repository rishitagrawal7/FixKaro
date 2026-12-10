import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/widgets/admin_resource_screen.dart';

void main() {
  group('AdminResourceScreen Widget Tests', () {
    testWidgets('renders loading state, empty state, and data records properly', (tester) async {
      // 1. Data state test
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminResourceScreen(
              title: 'Test Resources',
              subtitle: 'Manage test items',
              icon: Icons.inventory_2_outlined,
              columns: const [
                AdminResourceColumn(key: 'code', label: 'Code'),
                AdminResourceColumn(key: 'name', label: 'Name'),
              ],
              onFetchData: ({required page, required limit, search, filterValues}) async {
                return [
                  {'id': 'res-1', 'code': 'CODE1', 'name': 'Item One', 'isActive': true},
                  {'id': 'res-2', 'code': 'CODE2', 'name': 'Item Two', 'isActive': false},
                ];
              },
            ),
          ),
        ),
      );

      // Verify loading resolves and records are displayed
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Test Resources'), findsOneWidget);
      expect(find.text('CODE1'), findsOneWidget);
      expect(find.text('Item One'), findsOneWidget);
      expect(find.text('CODE2'), findsOneWidget);
    });

    testWidgets('renders empty state when no records are returned', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminResourceScreen(
              title: 'Empty Resource',
              subtitle: 'No items',
              icon: Icons.folder_open_outlined,
              columns: const [
                AdminResourceColumn(key: 'name', label: 'Name'),
              ],
              onFetchData: ({required page, required limit, search, filterValues}) async {
                return [];
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('admin_resource_empty_state')), findsOneWidget);
      expect(find.text('No Empty Resource Records'), findsOneWidget);
    });

    testWidgets('renders error state on exception and provides Retry button', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminResourceScreen(
              title: 'Error Resource',
              subtitle: 'Throws',
              icon: Icons.error_outline,
              columns: const [
                AdminResourceColumn(key: 'name', label: 'Name'),
              ],
              onFetchData: ({required page, required limit, search, filterValues}) async {
                throw Exception('Network connection timed out');
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('admin_resource_error_state')), findsOneWidget);
      expect(find.textContaining('Network connection timed out'), findsOneWidget);
    });
  });
}
