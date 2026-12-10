import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_quality_intelligence_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_first_city_golive_command_view.dart';

void main() {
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
