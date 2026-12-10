import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_hub_view.dart';

void main() {
  testWidgets(
      'AdminWorkersHubView excludes Phase 2 removed worker tabs (Training, Shifts & Attendance, Incentives)',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: AdminWorkersHubView(),
      ),
    );
    await tester.pump();

    expect(find.text('Worker 360'), findsOneWidget);
    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('KYC Review'), findsOneWidget);

    expect(find.text('Training'), findsNothing);
    expect(find.text('Shifts & Attendance'), findsNothing);
    expect(find.text('Incentives'), findsNothing);
  });
}
