import 'dart:convert';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_payout_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Its own file: the repository keeps the HTTP client of the zone it is first used in.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 24, 10);
  setUp(() => WorkerProfile.clock = () => today);
  tearDown(() => WorkerProfile.clock = DateTime.now);

  group('payout screen without account data', () {
    Object? account;
    for (final (name, data) in <(String, Object?)>[('no data', null), ('no balance in the data', <String, Object>{})]) {
      testWidgets('$name: error and Retry, never today + week as the balance', (tester) => http.runWithClient(() async {
          account = data;
          await tester.runAsync(() async {
            SharedPreferences.setMockInitialValues({});
            await FixKaroStorageService.instance.init();
            await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
          });
          WorkerRepository.instance.isLoggedInNotifier.value = true;
          WorkerRepository.instance.profileNotifier.value =
              WorkerProfile(todayEarnings: 450, weekEarnings: 700, earningsDate: today);
          addTearDown(() {
            WorkerRepository.instance.isLoggedInNotifier.value = false;
            WorkerRepository.instance.profileNotifier.value = const WorkerProfile();
          });
          await tester.pumpWidget(const MaterialApp(home: WorkerEarningsPayoutScreen()));
          await tester.pumpAndSettle();
          expect(find.text(tr('worker.earnings_payout.could_not_load_financial')), findsOneWidget);
          expect(find.textContaining('1150'), findsNothing);
          expect(find.textContaining('1,150'), findsNothing);
          expect(find.textContaining('₹'), findsNothing);
          await tester.pumpWidget(const SizedBox());
        }, () => MockClient((request) async => http.Response(
                jsonEncode({'success': true, 'data': request.url.path.endsWith('/payments/account') ? account : <Object>[]}),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'}))));
    }
  });
}
