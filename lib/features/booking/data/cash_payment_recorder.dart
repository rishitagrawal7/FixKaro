/// What happened when the customer said "I paid in cash".
enum CashRecordOutcome { recorded, failed, alreadyRunning }

/// Tells the server the customer paid in cash, once. A second tap while the first is still going does nothing;
/// the booking is shown as settled only after the server has said yes; and a retry after a failure or a timeout
/// reuses the same idempotency key, so the server can never record the payment twice.
class CashPaymentRecorder {
  CashPaymentRecorder({required this.record, required this.markSettled});

  /// Sends the request; true only when the server accepted it.
  final Future<bool> Function(String bookingId, double amount, String idempotencyKey) record;

  /// Shows the booking as settled on this phone.
  final void Function(String bookingId) markSettled;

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
      markSettled(bookingId);
      return CashRecordOutcome.recorded;
    } catch (_) {
      return CashRecordOutcome.failed;
    } finally {
      _running = false;
    }
  }
}
