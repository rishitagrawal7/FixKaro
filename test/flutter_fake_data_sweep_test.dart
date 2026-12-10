import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_digital_id_screen.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_quality_intelligence_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_first_city_golive_command_view.dart';

void main() {
  testWidgets('WorkerDigitalIdScreen does not display fake FK-W-78210 or 124 fallback', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WorkerDigitalIdScreen()));
    await tester.pumpAndSettle();
    expect(find.text('FixKaro Worker ID'), findsOneWidget);
    expect(find.textContaining('FK-W-78210'), findsNothing);
    expect(find.textContaining('124 Services'), findsNothing);
    expect(find.textContaining('4.8 ★'), findsNothing);
  });

  test('WorkerRepository.fetchCommunityFeed returns empty list when unauthenticated (no fake Ramesh story)', () async {
    final posts = await WorkerRepository.instance.fetchCommunityFeed();
    expect(posts, isEmpty);
  });

  testWidgets('AdminQualityIntelligenceView & AdminFirstCityGoliveCommandView render without fake 4.82/4.85/Bengaluru', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminQualityIntelligenceView())));
    await tester.pumpAndSettle();
    expect(find.textContaining('4.82'), findsNothing);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminFirstCityGoliveCommandView(repository: AdminRepository.instance))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bengaluru'), findsNothing);
    expect(find.textContaining('4.85'), findsNothing);
  });
}
