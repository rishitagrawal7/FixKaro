/// Which booking or job a push is about, for both mobile apps. A bare `id` counts only when the
/// type is absent or about a job: a support ticket's or payout's id must not open a booking screen.
String? pushBookingId(Map<String, dynamic> data) {
  final type = (data['type'] ?? '').toString().toUpperCase();
  final aboutJob = type.isEmpty || const ['BOOKING', 'JOB', 'TASK', 'SERVICE'].any(type.contains);
  final id = (data['bookingId'] ?? data['booking_id'] ?? data['jobId'] ?? data['taskId'] ?? (aboutJob ? data['id'] : null))
      ?.toString()
      .trim();
  return id == null || id.isEmpty ? null : id;
}
