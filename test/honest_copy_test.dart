import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/worker/services/worker_connectivity_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The apps promise only what they really do: no time limits, no guaranteed outcome, no "notified"
/// unless something is actually sent, and no SOS that pretends to reach someone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String en(Map<String, Map<String, String>> m, String k) => m['en']![k]!;
  String hi(Map<String, Map<String, String>> m, String k) => m['hi']![k]!;

  final rewritten = <(Map<String, Map<String, String>>, String)>[
    (customerStrings, 'booking_tracking.report_that_the_assigned_professional'),
    (customerStrings, 'booking_tracking.dispute_submitted_our_support_team'),
    (customerStrings, 'report_issue.a_support_executive_will_review'),
    (workerStrings, 'worker.support.no_response_messages_yet'),
    (workerStrings, 'worker.task_details.issue_reported_for_task'),
    (workerStrings, 'worker.task_details.status_updated_to_on'),
    (workerStrings, 'worker.support.need_assistance_with_a'),
    (commonStrings, 'ticket.sent'),
    (customerWebStrings, 'web.booking_details.your_complaint_has_been_registered'),
  ];

  test('rewritten messages make no time promise, guarantee or "notified" claim (English)', () {
    final promise = RegExp(r'within|\d+\s*(hours?|hrs?|minutes?|mins?)|immediately|soon|notified|will reach|will call|will help|will find', caseSensitive: false);
    for (final (map, key) in rewritten) {
      expect(en(map, key), isNot(matches(promise)), reason: key);
    }
  });

  test('Hindi versions exist, differ from English and promise no time', () {
    final promise = RegExp(r'\d+\s*घंटे|तुरंत|जल्द');
    for (final (map, key) in rewritten) {
      expect(hi(map, key), isNot(en(map, key)), reason: key);
      expect(hi(map, key), isNot(matches(promise)), reason: key);
    }
  });

  test('a no-show report only says another professional was found when the server found one', () {
    expect(BookingRepository.noShowMessageKey({'reassigned': true}), 'booking_tracking.no_show_recorded');
    expect(BookingRepository.noShowMessageKey({'reassigned': false}), 'booking_tracking.no_show_not_reassigned');
    expect(BookingRepository.noShowMessageKey({}), 'booking_tracking.no_show_not_reassigned');
    expect(en(customerStrings, 'booking_tracking.no_show_not_reassigned'), isNot(contains('Searching')));
    expect(en(workerStrings, 'worker.task_details.status_updated_to_on'), isNot(contains('customer')),
        reason: 'the status may only be saved offline, so nothing is claimed about the customer');
  });

  test('a queued SOS from an older app version is dropped, never sent', () async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    final sync = WorkerOfflineSyncService.instance;
    sync.queueNotifier.value = [];
    sync.testActionExecutor = null;
    WorkerConnectivityService.instance.isOnlineNotifier.value = false;
    try {
      await sync.enqueueAction(actionType: 'TRIGGER_SOS', targetId: 'general_sos', payload: {'reason': 'old build'});
      WorkerConnectivityService.instance.isOnlineNotifier.value = true;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await sync.processQueue(ignoreBackoff: true);
      expect(sync.queueNotifier.value.where((a) => a.actionType == 'TRIGGER_SOS'), isEmpty);
    } finally {
      sync.queueNotifier.value = [];
      WorkerConnectivityService.instance.isOnlineNotifier.value = true;
    }
    final source = File('lib/features/worker/services/worker_offline_sync_service.dart').readAsStringSync();
    final start = source.indexOf("case 'TRIGGER_SOS':");
    final sosCase = source.substring(start, source.indexOf('return true;', start));
    expect(sosCase, isNot(contains('api.')), reason: 'no request is made for a queued SOS');
  });

  test('no client code can trigger an SOS alert or show an "active SOS"', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') || f.path.endsWith('.arb'))) {
      final s = f.readAsStringSync();
      for (final bad in ['triggerSos', 'activeSosNotifier', 'workerSos', "'TRIGGER_SOS'", 'sosConfirmBody', 'sendSos', 'sos_active_tap_to']) {
        if (s.contains(bad) && !(bad == "'TRIGGER_SOS'" && f.path.endsWith('worker_offline_sync_service.dart'))) {
          hits.add('${f.path}: $bad');
        }
      }
    }
    expect(hits, isEmpty);
  });
}
