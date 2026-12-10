import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Runs [body] against a server that gives each path one answer.
Future<void> withServer(Map<String, Object> answers, Future<void> Function() body) => http.runWithClient(
      body,
      () => MockClient((request) async {
        for (final entry in answers.entries) {
          if (request.url.path.endsWith(entry.key)) {
            return http.Response(
              jsonEncode({'success': true, 'data': entry.value}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
        }
        return http.Response('{"success":false,"error":{"code":"NOT_FOUND","message":"Not found"}}', 404);
      }),
    );

const testCoupons = [
  {'code': 'FIXKARO150', 'title': 'Rs 150 off', 'description': '', 'type': 'FLAT', 'valuePaise': 15000, 'minOrderPaise': 50000},
  {'code': 'FIXKARO50', 'title': 'Rs 50 off', 'description': '', 'type': 'FLAT', 'valuePaise': 5000, 'minOrderPaise': 0},
];
const testCouponAnswers = <String, Object>{
  '/coupons': testCoupons,
  '/coupons/validate': {'isValid': true, 'discountAmount': 50, 'message': 'FIXKARO50 applied'},
};
