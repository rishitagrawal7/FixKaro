import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/profile/data/notification_repository.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// The notification centre lists what the server recorded, in the customer's language, and
/// remembers what was read.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final recorded = jsonDecode(File('test/fixtures/customer/notifications.json').readAsStringSync()) as Map;
  final items = (recorded['data'] as List).cast<Map>();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    NotificationRepository.instance.clearAll();
    ProfileRepository.instance.isLoggedInNotifier.value = true;
  });

  test('lists server events in English and Hindi, and keeps them read', () async {
    final repo = NotificationRepository.instance;
    final l10n = FixKaroLocalization.instance;
    addTearDown(() => l10n.currentLanguageNotifier.value = FixKaroLocalization.english);

    await withServer({'/customer/notifications': items}, repo.syncFromServer);
    expect(repo.notifications.where((n) => n.id.startsWith('srv-')), hasLength(items.length));
    final refund = repo.notifications.firstWhere((n) => n.type == 'server_REFUND');
    final source = items.firstWhere((i) => i['kind'] == 'REFUND');
    expect(refund.body, contains(source['bookingReference'] as String));
    expect(refund.body, contains(((source['amountPaise'] as num) / 100).toStringAsFixed(2)));
    expect(repo.unreadCount, items.length);

    repo.markAsRead(refund.id);
    l10n.currentLanguageNotifier.value = FixKaroLocalization.hindi;
    await withServer({'/customer/notifications': items}, repo.syncFromServer);
    final again = repo.notifications.firstWhere((n) => n.id == refund.id);
    expect(again.isRead, isTrue);
    expect(again.title, tr('notif_REFUND_title'));
    expect(again.title, isNot('Refund sent'));
    expect(repo.unreadCount, items.length - 1);
  });
}
