import '../services/localization_service.dart';

/// Support ticket status sent by the server (OPEN, IN_PROGRESS, ...), in the reader's language.
String ticketStatusLabel(String? status) {
  switch (status?.toUpperCase()) {
    case 'OPEN':
      return tr('ticket_status_open');
    case 'IN_PROGRESS':
      return tr('ticket_status_in_progress');
    case 'RESOLVED':
      return tr('ticket_status_resolved');
    case 'CLOSED':
      return tr('ticket_status_closed');
    default:
      return status ?? '';
  }
}

/// Refund status sent by the server (PROCESSED, PROCESSING, ...), in the reader's language.
String refundStatusLabel(String? status) {
  switch (status?.toUpperCase()) {
    case 'PROCESSED':
      return tr('refund_status_processed');
    case 'PROCESSING':
    case 'INITIATED':
    case 'PENDING':
      return tr('refund_status_processing');
    case 'FAILED':
      return tr('refund_status_failed');
    default:
      return status ?? '';
  }
}

/// A worker-side status code (PENDING, PAID, APPROVED, ...) in the reader's language; unknown codes stay as sent.
String workerStatusLabel(String? status) {
  const known = {
    'pending', 'processing', 'processed', 'requested', 'paid', 'failed', 'cancelled', 'approved', 'rejected',
    'purchased', 'settled', 'verified', 'active', 'credited', 'submitted', 'not_uploaded', 'bank',
  };
  final code = status?.toLowerCase() ?? '';
  return known.contains(code) ? tr('code_status_$code') : status ?? '';
}

/// A booking time slot in the reader's language. The slot itself (like "Custom Slot (5 Oct, 2:30 PM)")
/// is stored and sent to the server as written, so only what is shown is translated.
String timeSlotLabel(String slot) {
  final custom = RegExp(r'^Custom Slot \((.*)\)$').firstMatch(slot);
  if (custom != null) {
    var time = custom.group(1)!;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (var i = 0; i < months.length; i++) {
      time = time.replaceFirst(RegExp('\\b${months[i]}\\b'), tr('month_short_${i + 1}'));
    }
    return tr('time_slot_custom', {'time': time});
  }
  if (slot == 'Flexible (Anytime that day)') return tr('time_slot_flexible');
  return slot;
}
