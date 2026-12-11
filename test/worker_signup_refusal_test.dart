import 'dart:convert';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A sign-up the server refused (a pincode outside the pilot, say) used to be shown as a success.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(WorkerRepository, List<String>)> repo(int status) async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    final bodies = <String>[];
    final client = MockClient((req) async {
      if (!req.url.path.endsWith('/worker/onboarding')) return http.Response('{"success":true,"data":{}}', 200);
      bodies.add(req.body);
      return status == 201
          ? http.Response(jsonEncode({'success': true, 'data': {'fullName': 'Asha'}}), 201)
          : http.Response(jsonEncode({'success': false, 'error': {'code': 'ZONE_NOT_SUPPORTED', 'message': 'Outside the pilot zones.'}}), status);
    });
    final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: client))..isLoggedInNotifier.value = true;
    return (r, bodies);
  }

  Future<bool> signUp(WorkerRepository r) => r.completeRegistration(
        name: 'Asha', phone: '9876500011', email: 'a@example.com', avatarUrl: '/data/cache/photo.jpg', dateOfBirth: DateTime(1995),
        gender: 'Female', address: 'Lashkar', city: 'Gwalior', pincode: '474001', selectedServices: const ['Plumber'],
      );

  test('a refused sign-up fails with the reason', () async {
    final (r, _) = await repo(422);
    expect(await signUp(r), isFalse);
    expect(r.lastActionError, 'Outside the pilot zones.');
  });

  test('a good sign-up succeeds, and does not send a path on this phone as the photo', () async {
    final (r, bodies) = await repo(201);
    expect(await signUp(r), isTrue);
    expect(jsonDecode(bodies.single), isNot(contains('avatarUrl')));
  });

  test('the KYC screen reads the rejection and its reason from what the server sends', () {
    final shown = kycScreenStatus({
      'overallStatus': 'REJECTED',
      'documents': [
        {'documentNumber': 'TEST12345', 'status': 'REJECTED', 'rejectionReason': 'Photo is blurred'},
      ],
    })!;
    expect(shown['verificationStatus'], 'REJECTED');
    expect(shown['rejectionReason'], 'Photo is blurred');
    expect(shown['documentNumber'], '••••2345');
    expect(kycScreenStatus({'overallStatus': 'APPROVED', 'documents': []})!['verificationStatus'], 'VERIFIED');
  });

  test('going online while KYC is pending is refused with the reason, and the switch goes back', () async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    final client = MockClient((req) async => req.url.path.endsWith('/worker/availability')
        ? http.Response('{"success":false,"error":{"code":"KYC_PENDING","message":"KYC pending"}}', 403)
        : http.Response('{"success":true,"data":{}}', 200));
    final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: client))..isLoggedInNotifier.value = true;
    final queued = WorkerOfflineSyncService.instance.pendingCount;
    expect(await r.toggleAvailability(true), isFalse);
    expect(r.profileNotifier.value.isOnline, isFalse);
    expect(r.lastActionError, tr('worker.dashboard.kyc_pending_cannot_go_online'));
    expect(WorkerOfflineSyncService.instance.pendingCount, queued);
  });
}
