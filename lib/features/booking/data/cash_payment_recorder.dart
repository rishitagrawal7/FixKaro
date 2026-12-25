import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';

/// What happened when the customer said "I paid in cash".
enum CashRecordOutcome { recorded, failed, alreadyRunning, unknown }

/// Tells the server the customer paid in cash. The server records a request that the professional then
/// confirms, so a booking is shown as settled only when the server says so (after that confirmation), never
/// from this tap. A second tap while the first is still going does nothing, and a retry after a failure or a
/// timeout reuses the same idempotency key (sent as a header; the server's one-record-per-booking rule is
/// what actually prevents a double record).
class CashPaymentRecorder {
  CashPaymentRecorder({required this.record, required this.onRecorded});

  /// Sends the request; true only when the server accepted it.
  final Future<bool> Function(String bookingId, double amount, String idempotencyKey) record;

  /// Runs after the server accepted it (the app then refreshes the booking from the server).
  final void Function(String bookingId) onRecorded;

  bool _running = false;
  int _attempts = 0;
  final Map<String, String> _keys = {};

  /// Bookings whose "I paid in cash" the server accepted during this app session, so the screen shows
  /// "waiting for the professional to confirm" instead of asking for the money again (PJ-12).
  static const _storageKey = 'customer_cash_claimed_bookings';
  static Set<String>? _toldCache;
  static Set<String> get _told => _toldCache ??= _load(_storageKey);

  static Set<String> _load(String storageKey) {
    try {
      return (FixKaroStorageService.instance.getString(storageKey) ?? '').split(',').where((s) => s.isNotEmpty).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static void _save(String storageKey, Set<String> ids) {
    try {
      final all = ids.toList();
      FixKaroStorageService.instance.setString(storageKey, (all.length > 100 ? all.sublist(all.length - 100) : all).join(','));
    } catch (_) {}
  }

  /// Claims sent and not refused: still on the way, or never answered. The server may hold the cash
  /// claim, and its booking view cannot say so (an unconfirmed claim reads as "Pending").
  static const _unansweredKey = 'customer_cash_unanswered_bookings';
  static Set<String>? _unansweredCache;
  static Set<String> get _unanswered => _unansweredCache ??= _load(_unansweredKey);

  bool get isRunning => _running;

  bool hasRecorded(String bookingId) => _told.contains(bookingId);

  /// No online payment may be offered: the customer said the cash is handed over, and the server did not
  /// refuse that. Kept on this device, so it holds after a reload; another device cannot know it.
  static bool blocksOnlinePayment(String bookingId) => _told.contains(bookingId) || _unanswered.contains(bookingId);

  /// The claim got no answer, so "I paid in cash" is still offered to send it again.
  static bool isUnanswered(String bookingId) => !_told.contains(bookingId) && _unanswered.contains(bookingId);

  /// Tests only: forget what is in memory, as a page reload does.
  @visibleForTesting
  static void forgetMemory() {
    _toldCache = null;
    _unansweredCache = null;
  }

  Future<CashRecordOutcome> submit(String bookingId, double amount) async {
    if (_running) return CashRecordOutcome.alreadyRunning;
    _running = true;
    final key = _keys[bookingId] ??= 'cash-$bookingId-${DateTime.now().microsecondsSinceEpoch}-${++_attempts}';
    // Marked before sending, so a reload while it is on the way still offers no second payment
    final wasUnanswered = !_unanswered.add(bookingId);
    if (!wasUnanswered) _save(_unansweredKey, _unanswered);
    // A refusal clears only a mark this attempt made: an earlier unanswered one may still have landed
    CashRecordOutcome refused() {
      if (!wasUnanswered && _unanswered.remove(bookingId)) _save(_unansweredKey, _unanswered);
      return CashRecordOutcome.failed;
    }

    try {
      final accepted = await record(bookingId, amount, key);
      if (!accepted) return refused();
      _keys.remove(bookingId);
      _told.add(bookingId);
      _save(_storageKey, _told);
      if (_unanswered.remove(bookingId)) _save(_unansweredKey, _unanswered);
      onRecorded(bookingId);
      return CashRecordOutcome.recorded;
    } catch (e) {
      return e is ApiException && e.outcomeUnknown ? CashRecordOutcome.unknown : refused();
    } finally {
      _running = false;
    }
  }
}
