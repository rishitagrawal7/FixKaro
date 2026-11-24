import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/admin_main.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_login_view.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

void main() {
  testWidgets('AdminRootApp boots and displays AdminLoginView when unauthenticated', (WidgetTester tester) async {
    // Ensure repository is in unauthenticated state
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;

    await tester.pumpWidget(const AdminRootApp());
    await tester.pumpAndSettle();

    // Verify MaterialApp title and AdminLoginView rendered
    expect(find.byType(AdminRootApp), findsOneWidget);
    expect(find.byType(AdminLoginView), findsOneWidget);
    expect(find.text('FixKaro Operations'), findsOneWidget);
    expect(find.text('Admin & Operations Console'), findsOneWidget);
  });
}
