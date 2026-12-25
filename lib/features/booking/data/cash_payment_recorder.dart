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
  static Set<String> get _told {
    final cached = _toldCache;
    if (cached != null) return cached;
    var loaded = <String>{};
    try {
      loaded = (FixKaroStorageService.instance.getString(_storageKey) ?? '').split(',').where((s) => s.isNotEmpty).toSet();
    } catch (_) {}
    return _toldCache = loaded;
  }

  static void _saveTold() {
    try {
      final all = _told.toList();
      FixKaroStorageService.instance.setString(_storageKey, (all.length > 100 ? all.sublist(all.length - 100) : all).join(','));
    } catch (_) {}
  }

  bool get isRunning => _running;

  bool hasRecorded(String bookingId) => _told.contains(bookingId);

  Future<CashRecordOutcome> submit(String bookingId, double amount) async {
    if (_running) return CashRecordOutcome.alreadyRunning;
    _running = true;
    final key = _keys[bookingId] ??= 'cash-$bookingId-${DateTime.now().microsecondsSinceEpoch}-${++_attempts}';
    try {
      final accepted = await record(bookingId, amount, key);
      if (!accepted) return CashRecordOutcome.failed;
      _keys.remove(bookingId);
      _told.add(bookingId);
      _saveTold();
      onRecorded(bookingId);
      return CashRecordOutcome.recorded;
    } catch (e) {
      return e is ApiException && e.outcomeUnknown ? CashRecordOutcome.unknown : CashRecordOutcome.failed;
    } finally {
      _running = false;
    }
  }
}
