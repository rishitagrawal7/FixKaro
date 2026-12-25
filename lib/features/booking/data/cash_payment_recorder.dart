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

  /// Bookings whose "I paid in cash" the server accepted, so the screen shows "waiting for the
  /// professional to confirm" instead of asking for the money again (PJ-12).
  static const _storageKey = 'customer_cash_claimed_bookings';

  /// Claims sent and not refused: still on the way, or never answered. The server may hold the cash
  /// claim, and its booking view cannot say so (an unconfirmed claim reads as "Pending").
  static const _unansweredKey = 'customer_cash_unanswered_bookings';

  /// This tab's own claims, known before they are stored. Storage is read every time, never cached here.
  static final Set<String> _toldHere = {};
  static final Set<String> _unansweredHere = {};

  static Set<String> _stored(String storageKey) {
    try {
      return (FixKaroStorageService.instance.getString(storageKey) ?? '').split(',').where((s) => s.isNotEmpty).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Reads what other tabs have stored since; call before deciding whether money may be taken.
  static Future<void> reload() => FixKaroStorageService.instance.reload();

  /// Adds or removes one booking in what is stored now, so another tab's claims are never overwritten.
  static Future<void> _change(String storageKey, String bookingId, {required bool add}) async {
    await reload();
    try {
      final ids = _stored(storageKey);
      if (!(add ? ids.add(bookingId) : ids.remove(bookingId))) return;
      final all = ids.toList();
      await FixKaroStorageService.instance.setString(storageKey, (all.length > 100 ? all.sublist(all.length - 100) : all).join(','));
    } catch (_) {}
  }

  static bool _isTold(String bookingId) => _toldHere.contains(bookingId) || _stored(_storageKey).contains(bookingId);

  static bool _isMarked(String bookingId) => _unansweredHere.contains(bookingId) || _stored(_unansweredKey).contains(bookingId);

  bool get isRunning => _running;

  bool hasRecorded(String bookingId) => _isTold(bookingId);

  /// No online payment may be offered: the customer said the cash is handed over, and the server did not
  /// refuse that. Kept on this device, so it holds after a reload; another device cannot know it.
  static bool blocksOnlinePayment(String bookingId) => _isTold(bookingId) || _isMarked(bookingId);

  /// The claim got no answer, so "I paid in cash" is still offered to send it again.
  static bool isUnanswered(String bookingId) => !_isTold(bookingId) && _isMarked(bookingId);

  /// Tests only: forget what is in memory, as a page reload does.
  @visibleForTesting
  static void forgetMemory() {
    _toldHere.clear();
    _unansweredHere.clear();
  }

  Future<CashRecordOutcome> submit(String bookingId, double amount) async {
    if (_running) return CashRecordOutcome.alreadyRunning;
    _running = true;
    final key = _keys[bookingId] ??= 'cash-$bookingId-${DateTime.now().microsecondsSinceEpoch}-${++_attempts}';
    // Marked before sending, so a reload while it is on the way still offers no second payment
    var wasUnanswered = _isMarked(bookingId);
    _unansweredHere.add(bookingId);
    // A refusal clears only a mark this attempt made: an earlier unanswered one may still have landed
    Future<CashRecordOutcome> refused() async {
      if (!wasUnanswered) {
        _unansweredHere.remove(bookingId);
        await _change(_unansweredKey, bookingId, add: false);
      }
      return CashRecordOutcome.failed;
    }

    try {
      await reload();
      wasUnanswered = wasUnanswered || _stored(_unansweredKey).contains(bookingId);
      await _change(_unansweredKey, bookingId, add: true);
      final accepted = await record(bookingId, amount, key);
      if (!accepted) return await refused();
      _keys.remove(bookingId);
      _toldHere.add(bookingId);
      await _change(_storageKey, bookingId, add: true);
      _unansweredHere.remove(bookingId);
      await _change(_unansweredKey, bookingId, add: false);
      onRecorded(bookingId);
      return CashRecordOutcome.recorded;
    } catch (e) {
      return e is ApiException && e.outcomeUnknown ? CashRecordOutcome.unknown : await refused();
    } finally {
      _running = false;
    }
  }
}
