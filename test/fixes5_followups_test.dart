import 'dart:convert';
import 'dart:typed_data';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/strip_image_metadata.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_alerts_panel.dart';
import 'package:fixkaro_app/features/worker/services/worker_fcm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<int> _segment(int marker, String payload) =>
    [0xFF, marker, (payload.length + 2) >> 8, (payload.length + 2) & 0xFF, ...payload.codeUnits];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an APP14 segment that is not Adobe is dropped', () {
    final out = stripImageMetadata(Uint8List.fromList([
      0xFF, 0xD8, ..._segment(0xEE, 'SECRET-PLACE'), ..._segment(0xDA, 'ab'), 1, 2, 0xFF, 0xD9, //
    ]));
    expect(String.fromCharCodes(out), isNot(contains('SECRET-PLACE')));
  });

  test('a damaged photo that holds only IPTC is refused, not sent', () {
    final damaged = Uint8List.fromList([0xFF, 0xD8, ..._segment(0xED, 'Photoshop 3.0 CityName'), 0xFF, 0xDB, 0xFF, 0xFF]);
    expect(() => stripImageMetadata(damaged), throwsA(isA<ApiException>()));
  });

  test('a removed job does not open a details screen', () {
    final route = WorkerFcmService.resolveRouteForPayload({'type': 'JOB_REMOVED', 'jobId': 'b1'});
    expect((route.target, route.jobId), (WorkerNotificationTarget.notificationsInbox, null));
  });

  testWidgets('an alert row that cannot be read is never "Normal"', (tester) => http.runWithClient(() async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await FixKaroStorageService.instance.init();
      });
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdminOperationsAlertsPanel())));
      await tester.pumpAndSettle();
      expect(find.text('Normal'), findsNothing);
      expect(find.text('Server alerts: could not be loaded.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, () => MockClient((request) async {
          final path = request.url.path;
          final Object data = path.endsWith('/admin/alerts')
              ? {'alerts': ['x'], 'failedSources': <Object>[]}
              : path.endsWith('/pilot-health')
                  ? {'triggers': <Object>[], 'info': {'support': {'openSos': 0}}}
                  : {'alerts': {'stuckPayments': 0}};
          return http.Response(jsonEncode({'success': true, 'data': data}), 200,
              headers: {'content-type': 'application/json'});
        })));
}
