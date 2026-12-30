import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

void main() {
  for (final section in AdminNavSection.values) {
    testWidgets('admin layout ${section.name} desktop and tablet', (
      tester,
    ) async {
      final repo = AdminRepository.instance;
      repo.currentAdminNotifier.value = const AdminUser(
        id: 'test-admin',
        email: 'admin@example.test',
        name: 'Pilot',
        role: 'ADMIN',
      );
      repo.isAuthenticatedNotifier.value = true;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await FakeBackend().run(() async {
        for (final size in const [
          Size(1366, 768),
          Size(768, 1024),
          Size(1024, 768),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            MaterialApp(home: AdminShell(initialSection: section)),
          );
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(AdminShell), findsOneWidget);
          expect(find.byType(Scaffold), findsWidgets);
          expect(tester.takeException(), isNull, reason: '$section at $size');
        }
        if (section == AdminNavSection.dashboard) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.text('Search console'), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    });
  }
}
