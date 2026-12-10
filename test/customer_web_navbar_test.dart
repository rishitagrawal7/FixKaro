import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/customer_web/presentation/widgets/customer_web_navbar.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Notifications stay reachable at every phone width: the bell where it fits, the menu where it doesn't.
void main() {
  setUp(() => ProfileRepository.instance.isLoggedInNotifier.value = true);
  tearDown(() => ProfileRepository.instance.isLoggedInNotifier.value = false);

  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(appBar: PreferredSize(preferredSize: const Size.fromHeight(64), child: CustomerWebNavbar(selectedIndex: 0, onItemSelected: (_) {}))),
    ));
    await tester.pump();
  }

  testWidgets('at 360px the menu has Notifications', (tester) async {
    await pump(tester, 360);
    expect(find.byIcon(Icons.notifications_outlined), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text(tr('notifications')), findsOneWidget);
  });

  testWidgets('at 400px the bell is shown', (tester) async {
    await pump(tester, 400);
    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
  });
}
