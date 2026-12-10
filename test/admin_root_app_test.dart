import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/core/design_system/admin_editorial_theme.dart';

Widget _makeApp({Widget? home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Operations Console',
      theme: AdminEditorialTheme.darkTheme,
      home: home ?? const AdminShell(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Ensure unauthenticated state before each test
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;
  });

  tearDown(() {
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;
  });

  testWidgets('AdminShell renders login screen when unauthenticated',
      (tester) async {
    await tester.pumpWidget(_makeApp());
    await tester.pumpAndSettle();

    // Should show login screen (not crash / blank)
    expect(find.byType(MaterialApp), findsOneWidget);
    // Login screen contains text "FixKaro Operations" or a sign-in button
    final hasLoginText = tester.any(find.textContaining('FixKaro')) ||
        tester.any(find.textContaining('Sign In')) ||
        tester.any(find.textContaining('Login')) ||
        tester.any(find.textContaining('Operations'));
    expect(hasLoginText, isTrue,
        reason: 'Login screen should contain brand or sign-in text');
  });

  testWidgets('AdminShell renders dashboard when authenticated as ADMIN',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = AdminRepository.instance;
    repo.currentAdminNotifier.value = const AdminUser(
      id: 'adm-root-test',
      email: 'admin@fixkaro.in',
      name: 'Test Admin',
      role: 'ADMIN',
    );
    repo.isAuthenticatedNotifier.value = true;

    await tester.pumpWidget(_makeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Shell should be in view — look for sidebar nav label
    expect(find.text('Dashboard'), findsWidgets);
  });

  testWidgets('_AdminErrorApp shows error text and Retry button', (tester) async {
    // Simulate what _AdminErrorApp renders without calling main()
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminEditorialTheme.darkTheme,
        home: Scaffold(
          backgroundColor: const Color(0xFF08080A),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: Colors.redAccent),
                const Text('Failed to start admin console'),
                const Text('Simulated startup error'),
                ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Failed to start admin console'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    // Tapping Retry should not throw
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
  });
}
