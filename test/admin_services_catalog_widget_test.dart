import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_catalog_view.dart';

void main() {
  testWidgets('AdminServicesCatalogView renders and opens Create Service dialog', (WidgetTester tester) async {
    final mockCategories = [
      {'id': 'cat_plumbing', 'name': 'Plumbing', 'slug': 'plumbing'},
      {'id': 'cat_electrical', 'name': 'Electrical', 'slug': 'electrical'},
    ];
    final mockServices = [
      {
        'id': 'srv_1',
        'title': 'Tap & Pipe Repair',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 29900,
        'durationMinutes': 45,
        'isActive': true,
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialCategories: mockCategories,
            initialServices: mockServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify services listed
    expect(find.text('Tap & Pipe Repair'), findsOneWidget);
    expect(find.text('₹299'), findsOneWidget);
    expect(find.text('New Service'), findsOneWidget);

    // Tap New Service button
    await tester.tap(find.text('New Service'));
    await tester.pumpAndSettle();

    // Verify Create Service dialog appeared with required fields
    expect(find.text('Create New Catalog Service'), findsOneWidget);
    expect(find.text('Service Title *'), findsOneWidget);
    expect(find.text('Base Price (Rs) *'), findsOneWidget);
    expect(find.text('Create Service'), findsOneWidget);

    // Verify validation failure on empty submission
    await tester.tap(find.text('Create Service'));
    await tester.pumpAndSettle();
    expect(find.text('Service Title is required.'), findsOneWidget);
  });

  testWidgets('AdminServicesCatalogView shows Disable button and triggers confirmation', (WidgetTester tester) async {
    final mockCategories = [
      {'id': 'cat_plumbing', 'name': 'Plumbing', 'slug': 'plumbing'},
    ];
    final mockServices = [
      {
        'id': 'srv_1',
        'title': 'Tap & Pipe Repair',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 29900,
        'durationMinutes': 45,
        'isActive': true,
        'imageUrl': 'https://example.com/tap.jpg',
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialCategories: mockCategories,
            initialServices: mockServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Disable'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);

    await tester.tap(find.text('Disable'));
    await tester.pumpAndSettle();

    expect(find.text('Deactivate Service'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Confirm Disable in dialog
    final disableBtnInDialog = find.widgetWithText(ElevatedButton, 'Disable');
    expect(disableBtnInDialog, findsOneWidget);
    await tester.tap(disableBtnInDialog);
    await tester.pump();

    // Verify badge flipped immediately to DISABLED and button flipped to Enable
    expect(find.text('DISABLED'), findsOneWidget);
    expect(find.text('Enable'), findsOneWidget);
  });

  testWidgets('AdminServicesCatalogView filters by status chips', (WidgetTester tester) async {
    final mockCategories = [
      {'id': 'cat_plumbing', 'name': 'Plumbing', 'slug': 'plumbing'},
    ];
    final mockServices = [
      {
        'id': 'srv_active',
        'title': 'Active Plumbing',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 20000,
        'isActive': true,
      },
      {
        'id': 'srv_disabled',
        'title': 'Disabled Plumbing',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 30000,
        'isActive': false,
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialCategories: mockCategories,
            initialServices: mockServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both items exist in the list (chip counts reflect all services).
    // The disabled service chip shows count = 1 from _services (unfiltered)
    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Disabled (1)'), findsOneWidget);

    // Tap Disabled filter chip
    await tester.tap(find.text('Disabled (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Disabled Plumbing'), findsOneWidget);
    expect(find.text('Active Plumbing'), findsNothing);

    // Tap Active filter chip
    await tester.tap(find.text('Active (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Active Plumbing'), findsOneWidget);
    expect(find.text('Disabled Plumbing'), findsNothing);
  });

  testWidgets('AdminServicesCatalogView hides test-named services by default and reveals on toggle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockCategories = [
      {'id': 'cat_plumbing', 'name': 'Plumbing', 'slug': 'plumbing'},
    ];
    final mockServices = [
      {
        'id': 'srv_real',
        'title': 'Real AC Service',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 49900,
        'isActive': true,
      },
      {
        'id': 'srv_test_1',
        'title': 'Test Plumbing Fix',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 10000,
        'isActive': true,
      },
      {
        'id': 'srv_demo',
        'title': 'Demo Electrical Service',
        'categoryId': 'cat_plumbing',
        'basePricePaise': 20000,
        'isActive': true,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialCategories: mockCategories,
            initialServices: mockServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The Hide Test Services chip is present (and selected by default)
    expect(find.text('Hide Test Services'), findsOneWidget);

    // All (3) is in the chip but only 1 real service passes hideTest filter
    // The All-count chip shows total unfiltered services = 3
    expect(find.text('All (3)'), findsOneWidget);

    // Real service is visible; test/demo are hidden
    expect(find.text('Real AC Service'), findsOneWidget);
    expect(find.text('Test Plumbing Fix'), findsNothing);
    expect(find.text('Demo Electrical Service'), findsNothing);

    // Toggle off the Hide Test Services chip to reveal all
    await tester.tap(find.text('Hide Test Services'));
    await tester.pumpAndSettle();

    // All 3 are now visible
    expect(find.text('Real AC Service'), findsOneWidget);
    expect(find.text('Test Plumbing Fix'), findsOneWidget);
    expect(find.text('Demo Electrical Service'), findsOneWidget);
  });

  testWidgets('AdminServicesCatalogView customer preview card renders in Media tab', (WidgetTester tester) async {
    final mockCategories = [
      {'id': 'cat_ac', 'name': 'AC & Appliances', 'slug': 'ac'},
    ];
    final mockServices = [
      {
        'id': 'svc-preview',
        'title': 'AC Deep Cleaning',
        'categoryId': 'cat_ac',
        'basePricePaise': 49900,
        'isActive': true,
        'imageUrl': '',
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialCategories: mockCategories,
            initialServices: mockServices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Service row is visible
    expect(find.text('AC Deep Cleaning'), findsOneWidget);

    // Find and tap the edit icon (edit_rounded tooltip = 'Edit Service Details')
    final editBtn = find.byTooltip('Edit Service Details');
    expect(editBtn, findsOneWidget);
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    // Switch to Media tab (tab index 1)
    final mediaTab = find.text('Media');
    expect(mediaTab, findsOneWidget);
    await tester.tap(mediaTab);
    await tester.pumpAndSettle();

    // Customer preview card section should be visible
    expect(find.textContaining('Preview'), findsAtLeast(1));
    expect(find.textContaining('FixKaro Customer App Preview Card'), findsOneWidget);
  });
}
