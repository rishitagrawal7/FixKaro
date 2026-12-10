import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/features/admin/data/admin_base_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_area_view.dart';

class _TestBaseRepo extends AdminBaseRepository {}

void main() {
  test('AdminBaseRepository.checkSessionExpiry triggers onSessionExpired on 401 only', () {
    int expiredCalls = 0;
    AdminBaseRepository.onSessionExpired = () => expiredCalls++;
    final repo = _TestBaseRepo();

    repo.checkSessionExpiry(ApiException(code: 'BAD_REQUEST', message: 'Bad request', statusCode: 400));
    expect(expiredCalls, 0);

    repo.checkSessionExpiry(ApiException(code: 'UNAUTHORIZED', message: 'Unauthorized', statusCode: 401));
    expect(expiredCalls, 1);
    AdminBaseRepository.onSessionExpired = null;
  });

  testWidgets('AdminServiceAreaView renders Express Fee control at 1366x768 without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdminServiceAreaView(
            initialCities: [{'id': 'c1', 'name': 'Gwalior', 'state': 'MP', 'isActive': true}],
            initialAreas: [{'id': 'a1', 'pincode': '474001', 'areaName': 'Lashkar', 'cityId': 'c1', 'isActive': true}],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Express Fee:'), findsOneWidget);
    expect(find.textContaining('474001'), findsOneWidget);
  });

  testWidgets('AdminBookingsCenterView renders cleanly at tablet 768x1024', (tester) async {
    await tester.binding.setSurfaceSize(const Size(768, 1024));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AdminBookingsCenterView()),
      ),
    );
    await tester.pump();
    expect(find.text('Live Bookings Command Center'), findsOneWidget);
  });
}
