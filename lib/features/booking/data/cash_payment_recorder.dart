/// What happened when the customer said "I paid in cash".
enum CashRecordOutcome { recorded, failed, alreadyRunning }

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

  bool get isRunning => _running;

  Future<CashRecordOutcome> submit(String bookingId, double amount) async {
    if (_running) return CashRecordOutcome.alreadyRunning;
    _running = true;
    final key = _keys[bookingId] ??= 'cash-$bookingId-${DateTime.now().microsecondsSinceEpoch}-${++_attempts}';
    try {
      final accepted = await record(bookingId, amount, key);
      if (!accepted) return CashRecordOutcome.failed;
      _keys.remove(bookingId);
      onRecorded(bookingId);
      return CashRecordOutcome.recorded;
    } catch (_) {
      return CashRecordOutcome.failed;
    } finally {
      _running = false;
    }
  }
}
