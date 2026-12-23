import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/answering_worker_repo.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_service_areas_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_profile_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  testWidgets('WorkerServiceAreasScreen renders header, empty state and add action', (tester) async {
    final repo = await answeringWorkerRepo(tester, <Object>[]);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerServiceAreasScreen(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Operating Service Areas'), findsOneWidget);
    expect(find.text('No service areas set'), findsOneWidget);
    expect(find.text('Add Operating Area'), findsOneWidget);

    // Open add area sheet
    await tester.tap(find.text('Add Operating Area'));
    await tester.pumpAndSettle();

    expect(find.text('Add Service Operating Area'), findsOneWidget);
    expect(find.text('City'), findsOneWidget);
    expect(find.text('Area / Locality Name'), findsOneWidget);
    expect(find.text('6-digit Pincode'), findsOneWidget);
  });

  testWidgets('WorkerProfileView renders navigation entry for Operating Service Areas', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: WorkerProfileView(onLogout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Service Areas'), findsOneWidget);
  });
}

