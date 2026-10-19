import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_shift_tracker_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_inventory_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_tools_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_service_guides_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_feedback_screen.dart';

void main() {
  final repository = WorkerRepository.instance;

  group('5 New Worker Operational Features Tests', () {
    testWidgets('1. WorkerShiftTrackerScreen renders and displays shift controls', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerShiftTrackerScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Work Shift & Attendance'), findsOneWidget);
      expect(find.text('Weekly Shift History'), findsOneWidget);
      expect(find.text('Total Break'), findsOneWidget);
      expect(find.text('Jobs Today'), findsOneWidget);
    });

    test('1b. WorkerRepository shift tracking methods handle state transitions safely', () async {
      // Starting shift
      final started = await repository.startShift();
      expect(started, isTrue);
      expect(repository.activeShiftNotifier.value, isNotNull);
      expect(repository.profileNotifier.value.isOnline, isTrue);

      // Taking break
      final onBreak = await repository.toggleShiftBreak(isStartingBreak: true);
      expect(onBreak, isTrue);

      // Ending break
      final offBreak = await repository.toggleShiftBreak(isStartingBreak: false);
      expect(offBreak, isTrue);

      // Ending shift
      final ended = await repository.endShift();
      expect(ended, isTrue);
      expect(repository.activeShiftNotifier.value, isNull);
      expect(repository.profileNotifier.value.isOnline, isFalse);
    });

    testWidgets('2. WorkerInventoryScreen renders personal inventory management', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerInventoryScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Inventory & Stock'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    test('2b. WorkerRepository inventory CRUD operations succeed', () async {
      final initial = await repository.fetchInventory();
      expect(initial, isA<List>());

      final added = await repository.addInventoryItem(
        name: 'Brass Compression Nut 1/2"',
        category: 'Plumbing',
        quantity: 10,
        unit: 'pcs',
        lowStockThreshold: 4,
      );
      expect(added, isTrue);

      final updated = await repository.fetchInventory();
      final item = updated.firstWhere((it) => it['name'] == 'Brass Compression Nut 1/2"');
      expect(item['quantity'], equals(10));

      final deleted = await repository.deleteInventoryItem(item['id']);
      expect(deleted, isTrue);
    });

    testWidgets('3. WorkerToolsScreen renders equipment list and registration', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerToolsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Tools & Equipment'), findsOneWidget);
    });

    test('3b. WorkerRepository tools management operations succeed', () async {
      final initial = await repository.fetchTools();
      expect(initial, isA<List>());

      final registered = await repository.registerTool(
        name: 'Rotary Hammer Drill',
        category: 'Power Tools',
        condition: 'GOOD',
        serialNumber: 'RHD-2026-X',
      );
      expect(registered, isTrue);

      final updated = await repository.fetchTools();
      final tool = updated.firstWhere((t) => t['name'] == 'Rotary Hammer Drill');
      expect(tool['condition'], equals('GOOD'));

      final statusUpdated = await repository.updateTool(
        id: tool['id'],
        condition: 'NEEDS_REPAIR',
        status: 'MAINTENANCE_DUE',
      );
      expect(statusUpdated, isTrue);
    });

    testWidgets('4. WorkerServiceGuidesScreen renders SOP search and guides', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerServiceGuidesScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Service SOP Guides'), findsOneWidget);
      expect(find.text('Tap & Pipe Repair'), findsOneWidget);
      expect(find.text('Ceiling Fan Repair & Installation'), findsOneWidget);
    });

    test('4b. WorkerRepository fetchServiceGuides returns domain SOP content', () async {
      final guides = await repository.fetchServiceGuides();
      expect(guides, isNotEmpty);
      expect(guides.any((g) => g['serviceName'] == 'Tap & Pipe Repair'), isTrue);
    });

    testWidgets('5. WorkerFeedbackScreen renders tabs for giving feedback and history', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: FixKaroTheme.lightTheme,
          home: const WorkerFeedbackScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Product Feedback'), findsOneWidget);
      expect(find.text('Give Feedback'), findsOneWidget);
      expect(find.text('My Submissions'), findsOneWidget);
      expect(find.text('Help Improve FixKaro Partner App'), findsOneWidget);
    });

    test('5b. WorkerRepository feedback submission and history succeed', () async {
      final submitted = await repository.submitFeedback(
        category: 'FEATURE_REQUEST',
        title: 'Hindi audio navigation prompt',
        description: 'Provide voice guidance for arrival address details.',
      );
      expect(submitted, isNotNull);
      expect(submitted!['title'], equals('Hindi audio navigation prompt'));

      final list = await repository.fetchFeedbackList();
      expect(list.any((f) => f['id'] == submitted['id']), isTrue);
    });
  });
}
