import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// One stateful fake of the API, shared by the customer, worker and admin apps.
/// Route shapes, envelopes, status names and error codes follow backend/src (cited per route).
/// The ids are real UUIDs because the server's schemas require them.
const customerUserId = '11111111-1111-4111-8111-111111111111';
const workerUserId = '22222222-2222-4222-8222-222222222222';
const workerProfileId = '33333333-3333-4333-8333-333333333333';
const addressId = '44444444-4444-4444-8444-444444444444';

class FakeBooking {
  FakeBooking(this.id, this.reference, this.subtotalPaise, this.start);
  final String id;
  final String reference;
  final int subtotalPaise;
  DateTime start;
  DateTime get end => start.add(const Duration(hours: 2));
  int get taxPaise => subtotalPaise * 18 ~/ 100;
  int get totalPaise => subtotalPaise + taxPaise;
  String status = 'CONFIRMED';
  String title = 'Ceiling Fan Repair';
  String? workerId;
  bool arrived = false;
  bool cashConfirmed = false;
  bool cashHandedIn = false;
  int earnedPaise = 0;

  /// Set for the statuses cash never produces (Refunded, Partially Paid).
  String? paymentStatus;
  bool readyForCompletion = false;
  String? cancellationReason;
  Map<String, dynamic>? review;
  final List<String> audit = [];
}

class FakeBackend {
  final Map<String, FakeBooking> bookings = {};
  final List<Map<String, dynamic>> addresses = [];
  final List<Map<String, dynamic>> tickets = [];
  final List<Map<String, dynamic>> workerPayouts = [];
  bool workerOnline = true;
  String workerDeletionStatus = 'NONE';
  bool workerArrivedSlotStarted = true;
  static const startOtp = '4321';
  static const completionPin = '8765';

  /// Paths whose next calls get no answer (the connection drops).
  final Set<String> down = {};

  /// Every call as "METHOD /path", and the ones no route matched.
  final List<String> calls = [];
  final List<String> unknown = [];

  /// Requests whose path ends with a key here wait for it: a slow server.
  final Map<String, Completer<void>> holds = {};

  int _next = 0; // never reused, so what one test kept on the phone cannot match the next

  /// Every request that had a body, in order.
  final List<({String path, Map<String, dynamic> body})> sent = [];

  /// Paths the server acts on but whose reply never arrives (the client times out).
  final Set<String> lostReply = {};

  /// What an admin cancel refunds, when it is less than what was paid.
  int? refundPaise;

  /// The financial adjustment log, and whether reading it is refused.
  final List<Map<String, dynamic>> adjustments = [];
  bool adjustmentsUnreadable = false;

  void reset() {
    adjustments.clear();
    adjustmentsUnreadable = false;
    sent.clear();
    lostReply.clear();
    refundPaise = null;
    bookings.clear();
    addresses.clear();
    tickets.clear();
    workerPayouts.clear();
    down.clear();
    calls.clear();
    unknown.clear();
    holds.clear();
    workerCreditPaise = 0;
    refundFails = false;
    approvals.clear();
    failedAlertSources = [];
    configWritesRefused = false;
    workerOnline = true;
    workerDeletionStatus = 'NONE';
    servicePricePaise = 29900;
  }

  MockClient client() => MockClient(handle);

  /// Runs [body] with every `http.Client()` talking to this backend.
  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(body, client);

  FakeBooking addBooking({int subtotalPaise = 29900, DateTime? start, String status = 'CONFIRMED', bool assigned = false}) {
    final n = ++_next;
    final b = FakeBooking('aaaaaaaa-0000-4000-8000-00000000000$n', 'FK-2026-00000$n', subtotalPaise,
        start ?? DateTime.now().add(const Duration(days: 2)));
    b.status = status;
    if (assigned) b.workerId = workerProfileId;
    bookings[b.id] = b;
    return b;
  }

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
  static http.Response _ok(Object? data, [int status = 200]) => _json(status, {'success': true, 'data': data});
  static http.Response _no(int status, String code, [String? message]) => _json(status, {
        'success': false,
        'error': {'code': code, 'message': message ?? code, 'requestId': 'req-test'},
      });

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    final method = req.method;
    calls.add('$method $path');
    if (down.any(path.endsWith)) throw http.ClientException('Connection closed before full header was received');
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    final s = path.split('/').skip(1).toList();
    for (final held in holds.entries) {
      if (path.endsWith(held.key)) await held.value.future;
    }
    // The pin-code lookup the web location dialog uses (api.postalpincode.in)
    if (s.first == 'pincode') {
      return http.Response(jsonEncode([{'Status': 'Success', 'PostOffice': [{'Name': 'City Centre', 'District': 'Gwalior', 'State': 'Madhya Pradesh', 'Pincode': s.last}]}]), 200);
    }
    if (method == 'GET' && s.length == 2 && s.first == 'service-areas') return _ok({'isServiceable': true, 'cityName': 'Gwalior'});
    if (req.body.isNotEmpty) sent.add((path: path, body: body));
    final res = _customer(method, path, s, body) ?? _worker(method, path, s, body) ?? _admin(method, path, s, body);
    if (lostReply.any(path.endsWith)) throw TimeoutException('No reply');
    if (res != null) return res;
    unknown.add('$method $path');
    return _no(404, 'NOT_FOUND', 'Route not found');
  }

  // ---- Customer -----------------------------------------------------------

  /// backend/src/services/customer-booking-view.service.ts:53-112 (never the worker's phone number)
  Map<String, dynamic> customerView(FakeBooking b) => {
        'id': b.id,
        'bookingReference': b.reference,
        'status': b.status,
        'scheduledStartTime': b.start.toUtc().toIso8601String(),
        'scheduledEndTime': b.end.toUtc().toIso8601String(),
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'subtotalPaise': b.subtotalPaise,
        'discountPaise': 0,
        'expressFeePaise': 0,
        'taxPaise': b.taxPaise,
        'carriedFeePaise': 0,
        'totalPaise': b.totalPaise,
        'totalRupees': b.totalPaise / 100,
        'amountDuePaise': b.cashConfirmed ? 0 : b.totalPaise,
        'isExpress': false,
        'couponCode': null,
        'cancellationReason': b.status == 'CANCELLED' ? b.cancellationReason : null,
        'cancellationFeePaise': 0,
        'paymentStatus': b.paymentStatus ?? (b.cashConfirmed ? 'Paid in Cash' : 'Pending'),
        'paymentMethod': 'Pay on Completion',
        'refund': null,
        'address': {'id': addressId, 'label': 'HOME', 'houseFlat': '12A', 'streetArea': 'Green Avenue', 'city': 'Gwalior', 'state': 'Madhya Pradesh', 'pincode': '474001'},
        'items': [
          {'serviceId': 'fan-repair', 'title': b.title, 'categoryId': 'electrician', 'durationMinutes': 45, 'quantity': 1, 'unitPricePaise': b.subtotalPaise},
        ],
        'itemsCount': 1,
        'assignedProfessional': b.workerId == null
            ? null
            : {'id': b.workerId, 'name': 'Vikram Singh', 'avatarUrl': null, 'rating': 4.8, 'completedJobs': 12, 'isVerified': true},
        'photos': {'before': <String>[], 'after': <String>[]},
        'review': b.review,
      };

  /// booking.controller.ts:715-731: the codes are sent to the customer only
  Map<String, dynamic> _codes(FakeBooking b) =>
      const {'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'}.contains(b.status)
          ? {'startJobOtp': startOtp, 'completionPin': completionPin}
          : {};

  http.Response? _customer(String method, String path, List<String> s, Map<String, dynamic> body) {
    if (path == '/addresses') {
      // address.controller.ts:25-36, 98-110
      if (method == 'GET') return _ok(addresses);
      if ('${body['houseFlat'] ?? ''}'.isEmpty ||
          '${body['streetArea'] ?? ''}'.isEmpty ||
          (body.containsKey('state') && body['state'] is! String) ||
          !RegExp(r'^\d{6}$').hasMatch('${body['pincode']}')) {
        return _no(400, 'VALIDATION_ERROR');
      }
      final saved = {...body, 'id': addressId};
      addresses.add(saved);
      return _ok(saved, 201);
    }
    if (path == '/coupons') return _ok(<Object>[]);
    if (path == '/coupons/validate') return _ok({'isValid': true, 'discountAmount': 50, 'message': 'FIXKARO50 applied'});
    if (path == '/customer/late-fee') return _ok({'pendingPaise': 0});
    if (path == '/bookings/quote') return _ok(quoteFor(servicePricePaise, coupon: body['couponCode'] != null));
    if (path == '/cash-collections/request') {
      // cash-collection.controller.ts:466-556
      final b = bookings[body['bookingId']];
      if (b == null) return _no(404, 'NOT_FOUND');
      if (b.workerId == null) return _no(409, 'WORKER_NOT_ASSIGNED');
      b.audit.add('CUSTOMER_CASH_HANDOVER_REQUESTED');
      return _ok({'bookingId': b.id, 'amountPaise': b.totalPaise, 'status': b.cashConfirmed ? 'CASH_SETTLED' : 'CASH_COLLECTION_REQUESTED'});
    }
    if (path == '/bookings') {
      if (method == 'GET') {
        return _json(200, {
          'success': true,
          'data': bookings.values.map(customerView).toList().reversed.toList(),
          'pagination': {'page': 1, 'limit': 20, 'total': bookings.length, 'totalPages': 1, 'hasMore': false},
        });
      }
      // booking.controller.ts:636-657
      final q = quoteFor(servicePricePaise, coupon: body['couponCode'] != null);
      final b = addBooking(subtotalPaise: q['subtotalPaise'] as int, start: DateTime.parse('${body['scheduledStartTime']}').toLocal());
      final data = customerView(b);
      return _ok(data, 201);
    }
    if (s.length >= 2 && s[0] == 'bookings') {
      final b = bookings[s[1]];
      if (b == null) return _no(404, 'NOT_FOUND', 'Booking not found');
      final action = s.length > 2 ? s[2] : null;
      switch ((method, action)) {
        case ('GET', null):
          return _ok({...customerView(b), ..._codes(b)});
        case ('GET', 'tracking'):
          // location-distance.service.ts:482-531
          return _ok({
            'bookingId': b.id,
            'bookingReference': b.reference,
            'bookingStatus': b.status,
            'isAssigned': b.workerId != null,
            'worker': null,
            'eta': null,
            'workerLocation': null,
            'executionProgress': b.status == 'COMPLETED' ? 'COMPLETED' : b.readyForCompletion ? 'READY_FOR_COMPLETION' : b.status == 'WORK_IN_PROGRESS' ? 'IN_PROGRESS' : null,
            'workerArrival': {'hasArrived': b.arrived, 'arrivedAt': null, 'waitingPeriodMinutes': 15},
            ..._codes(b),
          });
        case ('POST', 'cancel'):
          // booking.controller.ts:1757-1890
          if (const {'COMPLETED', 'CANCELLED'}.contains(b.status)) return _no(400, 'TERMINAL_JOB_STATE', 'Cannot cancel a booking in ${b.status} status.');
          if (b.status == 'WORK_IN_PROGRESS') {
            return _no(400, 'CANCELLATION_NOT_ALLOWED', 'Cannot cancel booking while service is actively in progress or service professional has already arrived on-site. Please contact FixKaro Support.');
          }
          if (b.arrived) return _no(400, 'CANCELLATION_NOT_ALLOWED', 'Your professional has already arrived. Please contact FixKaro Support to cancel.');
          b.status = 'CANCELLED';
          b.cancellationReason = body['reason'] as String?;
          return _ok({'id': b.id, 'bookingReference': b.reference, 'status': b.status});
        case ('POST', 'reschedule'):
          // booking.controller.ts:1400-1628
          if (const {'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED', 'CANCELLED'}.contains(b.status) || b.arrived) {
            return _no(400, 'RESCHEDULE_NOT_ALLOWED', 'Cannot reschedule a booking in ${b.status} status.');
          }
          final hour = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)').firstMatch('${body['newScheduledSlot']}')!;
          var h = int.parse(hour.group(1)!) % 12;
          if (hour.group(3) == 'PM') h += 12;
          final d = DateTime.parse('${body['newScheduledDate']}');
          b.start = DateTime(d.year, d.month, d.day, h, int.parse(hour.group(2)!));
          return _ok({'id': b.id, 'status': b.status, 'scheduledStartTime': b.start.toUtc().toIso8601String(), 'scheduledEndTime': b.end.toUtc().toIso8601String()});
        case ('POST', 'worker-no-show'):
          // booking.controller.ts:1677-1755
          if (b.status != 'ASSIGNED' && b.status != 'WORKER_EN_ROUTE') return _no(400, 'INVALID_STATUS_FOR_NO_SHOW');
          if (b.start.isAfter(DateTime.now())) return _no(400, 'TOO_EARLY_FOR_NO_SHOW', 'You can report this once your booking time has started.');
          if (b.arrived) return _no(400, 'WORKER_HAS_ARRIVED');
          b.status = 'ASSIGNING_WORKER';
          b.workerId = null;
          // booking.controller.ts:1745 (assignedWorker is set when someone else was found)
          return _ok({'bookingId': b.id, 'reassigned': false, 'assignedWorker': null});
        case ('POST', 'confirm'):
          // booking.controller.ts:2186-2236
          if (b.status != 'WORK_IN_PROGRESS' && b.status != 'COMPLETED') return _no(400, 'INVALID_STATUS_FOR_CONFIRMATION');
          if (b.status != 'COMPLETED' && !b.readyForCompletion) return _no(400, 'WORKER_NOT_READY', 'Worker has not marked the service as ready for completion yet.');
          b.status = 'COMPLETED';
          return _ok({'id': b.id, 'status': b.status});
        case ('PATCH', 'progress'):
          // booking.controller.ts:2071-2170, booking.routes.ts:50
          if (const {'COMPLETED', 'CANCELLED'}.contains(b.status)) return _no(400, 'TERMINAL_JOB_STATE');
          if (body['progress'] == 'READY_FOR_COMPLETION') b.readyForCompletion = true;
          return _ok({'bookingId': b.id, 'progress': body['progress']});
        case ('POST', 'review'):
          // booking.controller.ts:809-930
          if (b.status != 'COMPLETED') return _no(400, 'BOOKING_NOT_COMPLETED', 'Reviews can only be submitted for completed bookings.');
          if (b.review != null) return _no(409, 'DUPLICATE_REVIEW', 'Review has already been submitted for this booking.');
          b.review = {'rating': body['rating'], 'comment': body['comment'], 'tags': body['tags'] ?? <String>[], 'createdAt': DateTime.now().toUtc().toIso8601String()};
          return _ok(b.review, 201);
        case ('POST', 'dispute'):
          // booking.controller.ts:2372-2530
          if (tickets.any((t) => t['bookingId'] == b.id && t['status'] == 'OPEN')) {
            return _no(409, 'DUPLICATE_DISPUTE', 'An active dispute is already in progress for this booking.');
          }
          final t = _ticket(workerId: b.workerId == null ? customerUserId : workerUserId, sender: customerUserId, role: 'CUSTOMER', bookingId: b.id, category: '${body['category']}', subject: '${body['subject'] ?? body['category']}', description: '${body['description']}', priority: 'HIGH');
          return _ok({'ticketId': t['id'], 'bookingId': b.id, 'status': 'OPEN', 'createdAt': t['createdAt']}, 201);
        case ('GET', 'disputes'):
          return _ok(tickets.where((t) => t['bookingId'] == b.id).toList());
        case ('GET', 'extra-work-quotes'):
          return _ok(<Object>[]);
      }
    }
    return null;
  }

  /// booking.controller.ts:222-246; total = subtotal - discount + tax (pricing.service.ts:206)
  static Map<String, dynamic> quoteFor(int subtotal, {bool coupon = false}) {
    final discount = coupon ? 5000 : 0;
    final price = PricingEngine.calculate(basePrice: subtotal / 100, discountAmount: discount / 100);
    return {
      'subtotalPaise': subtotal,
      'subtotalRupees': subtotal / 100,
      'taxPaise': (price.tax * 100).round(),
      'taxRupees': price.tax,
      'discountPaise': discount,
      'discountRupees': discount / 100,
      'expressFeePaise': 0,
      'expressFeePaiseRupees': 0,
      'isExpress': false,
      'isExpressSupported': false,
      'totalPaise': (price.totalAmount * 100).round(),
      'totalRupees': price.totalAmount,
      'items': <Object>[],
    };
  }

  /// What the server charges for the one service being booked.
  int servicePricePaise = 29900;

  Map<String, dynamic> _ticket({required String workerId, required String sender, required String role, String? bookingId, required String category, required String subject, required String description, required String priority}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final id = 'bbbbbbbb-0000-4000-8000-00000000000${tickets.length + 1}';
    final t = <String, dynamic>{
      'id': id,
      'workerId': workerId,
      'bookingId': bookingId,
      'category': category,
      'subject': subject,
      'description': description,
      'status': 'OPEN',
      'priority': priority,
      'createdAt': now,
      'messages': [
        {'id': 'm-$id', 'senderId': sender, 'senderRole': role, 'messageText': description, 'createdAt': now},
      ],
    };
    tickets.add(t);
    return t;
  }

  // ---- Worker -------------------------------------------------------------

  /// worker.controller.ts:2112-2130 (assigned), 1025-1046 (open: area only)
  Map<String, dynamic> workerView(FakeBooking b, {bool open = false}) => {
        'id': b.id,
        'bookingReference': b.reference,
        'status': b.status,
        'scheduledStartTime': b.start.toUtc().toIso8601String(),
        'scheduledEndTime': b.end.toUtc().toIso8601String(),
        'totalAmountPaise': b.totalPaise,
        'estimatedEarningsPaise': b.subtotalPaise * 85 ~/ 100,
        if (!open) 'clientName': 'Rishi',
        if (open)
          'area': {'streetArea': 'Green Avenue', 'city': 'Gwalior', 'pincode': '474001'}
        else
          'address': {'houseFlat': '12A', 'streetArea': 'Green Avenue', 'city': 'Gwalior', 'pincode': '474001'},
        'items': [
          {'id': 'item-1', 'title': b.title, 'category': 'Electrician', 'quantity': 1},
        ],
      };

  http.Response? _worker(String method, String path, List<String> s, Map<String, dynamic> body) {
    if (s.isEmpty || s[0] != 'worker') return null;
    // worker.controller.ts:2551-2574
    if (method == 'GET' && path == '/worker/kyc/status') {
      return _ok({'overallStatus': 'NOT_SUBMITTED', 'documents': <Object>[]});
    }
    // worker.controller.ts:5108-5162
    if (method == 'GET' && path == '/worker/account/deletion-request') {
      return _ok({'status': workerDeletionStatus});
    }
    if (method == 'POST' && path == '/worker/account/deletion-request/cancel') {
      if (workerDeletionStatus != 'PENDING') return _no(404, 'NOT_FOUND');
      workerDeletionStatus = 'CANCELLED';
      return _ok(null);
    }
    if (path == '/worker/availability') {
      workerOnline = body['isOnline'] == true;
      return _ok({'id': workerProfileId, 'isOnline': workerOnline});
    }
    // GET account and payouts use the worker views in worker.controller.ts.
    if (path == '/worker/payments/account' && method == 'GET') {
      return _ok({
        ..._workerBalance(),
        'workerId': workerUserId,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
    }
    if (path == '/worker/payouts/eligibility' && method == 'GET') return _ok({'eligible': true});
    if (path == '/worker/payments/methods' && method == 'GET') return _ok(<Object>[]);
    if (path == '/worker/payouts' && method == 'GET') return _ok(workerPayouts);
    if (path == '/worker/payouts/request' && method == 'POST') {
      final amount = body['amountPaise'];
      if (amount is! int || amount <= 0) return _no(400, 'INVALID_AMOUNT');
      if (amount > _workerBalance()['availableBalancePaise']!) {
        return _no(400, 'INSUFFICIENT_BALANCE');
      }
      final request = <String, dynamic>{
        'id': 'test-payout-${workerPayouts.length + 1}',
        'workerId': workerUserId,
        'amountPaise': amount,
        'payoutMethodId': null,
        'status': 'REQUESTED',
        'providerReference': null,
        'failureReason': null,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      workerPayouts.add(request);
      return _ok(request, 201);
    }
    if (s.length >= 2 && s[1] == 'ratings') {
      // worker.controller.ts:4078-4141
      final rated = bookings.values.where((b) => b.review != null).toList();
      if (s.length == 3) {
        final avg = rated.isEmpty ? 0 : rated.fold<num>(0, (sum, b) => sum + (b.review!['rating'] as num)) / rated.length;
        return _ok({'averageRating': avg, 'totalReviews': rated.length});
      }
      return _ok([
        for (final b in rated)
          {'id': 'r-${b.id}', 'bookingId': b.id, 'score': b.review!['rating'], 'reviewText': b.review!['comment'], 'createdAt': b.review!['createdAt'], 'customerName': 'Customer (0001)'},
      ]);
    }
    if (s.length >= 3 && s[1] == 'support' && s[2] == 'tickets') {
      // worker.controller.ts:4147-4292
      final mine = tickets.where((t) => t['workerId'] == workerUserId).toList();
      if (s.length == 3) {
        if (method == 'GET') return _ok(mine);
        if (body['category'] == null || body['subject'] == null || body['description'] == null) return _no(400, 'BAD_REQUEST', 'category, subject, and description are required.');
        final ref = body['bookingId'] as String?;
        if (ref != null && !bookings.containsKey(ref)) return _no(404, 'BOOKING_NOT_FOUND', 'Booking referenced in support ticket does not exist.');
        const valid = ['PAYMENT', 'JOB_ISSUE', 'ACCOUNT', 'TECHNICAL', 'OTHER'];
        final category = '${body['category']}'.toUpperCase();
        return _ok(_ticket(workerId: workerUserId, sender: workerUserId, role: 'WORKER', bookingId: ref, category: valid.contains(category) ? category : 'OTHER', subject: '${body['subject']}', description: '${body['description']}', priority: '${body['priority'] ?? 'MEDIUM'}'), 201);
      }
      final found = mine.where((t) => t['id'] == s[3]);
      if (found.isEmpty) return _no(404, 'NOT_FOUND', 'Support ticket not found.');
      if (s.length == 4) return _ok(found.first);
      return _ok(found.first['messages']);
    }
    if (s.length < 3 || s[1] != 'jobs') return null;
    final mine = bookings.values.where((b) => b.workerId == workerProfileId);
    const active = {'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'};
    switch (s[2]) {
      case 'eligible':
        return _ok(workerOnline
            ? [for (final b in bookings.values) if (b.status == 'CONFIRMED' || b.status == 'ASSIGNING_WORKER') workerView(b, open: true)]
            : <Object>[]);
      case 'assigned':
        return _ok([for (final b in mine) if (active.contains(b.status)) workerView(b)]);
      case 'active':
        final list = [for (final b in mine) if (active.contains(b.status)) workerView(b)];
        return _ok(list.isEmpty ? null : list.first);
      case 'history':
        return _ok([
          for (final b in mine)
            if (b.status == 'COMPLETED' || b.status == 'CANCELLED') {...workerView(b), 'cancellationReason': b.cancellationReason},
        ]);
    }
    final b = bookings[s[2]];
    if (b == null) return _no(404, 'NOT_FOUND', 'Booking not found');
    final isMine = b.workerId == workerProfileId;
    final isOpen = b.status == 'CONFIRMED' || b.status == 'ASSIGNING_WORKER';
    final action = s.length > 3 ? s[3] : null;
    if (action == 'accept') {
      // worker.controller.ts:1050-1410
      if (isMine && b.status == 'ASSIGNED') {
        b.audit.add('WORKER_ACCEPTED_JOB');
        return _ok({'booking': {'id': b.id, 'status': b.status}});
      }
      if (b.workerId != null && !isMine) return _no(409, 'JOB_ALREADY_CLAIMED', 'This job has already been claimed by another worker.');
      // worker.controller.ts:1207
      if (!isOpen) return _no(400, 'INVALID_BOOKING_STATE', 'Cannot claim job in status ${b.status}');
      b.status = 'ASSIGNED';
      b.workerId = workerProfileId;
      b.audit.add('WORKER_ACCEPTED_JOB');
      return _ok({'booking': {'id': b.id, 'bookingReference': b.reference, 'status': b.status}});
    }
    if (!isMine && !(action == null && isOpen)) {
      return _no(403, 'FORBIDDEN', 'Access denied. You do not have permission to view this job.');
    }
    switch (action) {
      case null:
        // worker.controller.ts:1807-1850
        return _ok({
          ...workerView(b),
          if (!isMine) 'clientName': null,
          'paymentStatus': !isMine ? null : (b.cashConfirmed ? 'CASH_COLLECTED' : 'CASH_DUE'),
          'cashDuePaise': !isMine || b.cashConfirmed ? 0 : b.totalPaise,
          'cancellationReason': b.cancellationReason,
          'timeline': <Object>[],
        });
      case 'cancel':
        // worker.controller.ts:2329-2379
        if (!active.contains(b.status)) return _no(400, 'INVALID_BOOKING_STATE');
        b.status = 'CANCELLED';
        b.cancellationReason = body['reason'] as String?;
        return _ok({'id': b.id, 'bookingReference': b.reference, 'status': b.status,
          'cancellationReason': b.cancellationReason});
      case 'decline':
        // worker.controller.ts:1857-1975
        if (b.status != 'ASSIGNED') return _no(400, 'INVALID_STATE_FOR_DECLINE', 'Cannot decline job in status ${b.status}.');
        b.status = 'ASSIGNING_WORKER';
        b.workerId = null;
        return _ok({'id': b.id, 'status': b.status});
      case 'arrive':
        // worker.controller.ts:5950-6095
        b.arrived = true;
        return _ok({'bookingId': b.id, 'arrivedAt': DateTime.now().toUtc().toIso8601String(), 'waitingPeriodMinutes': 15});
      case 'status':
        // worker.controller.ts:1414-1700; transitions booking-state.service.ts:7-19
        final target = '${body['status']}';
        if (b.status == target) return _ok({'booking': {'id': b.id, 'status': b.status}});
        const next = {'ASSIGNED': 'WORKER_EN_ROUTE', 'WORKER_EN_ROUTE': 'WORK_IN_PROGRESS', 'WORK_IN_PROGRESS': 'COMPLETED'};
        if (next[b.status] != target) return _no(400, 'INVALID_TRANSITION', "Illegal booking status transition from '${b.status}' to '$target'");
        if (target == 'WORK_IN_PROGRESS' && body['startJobOtp'] != startOtp) return _no(400, 'INVALID_START_JOB_OTP', 'Invalid customer job start OTP. Attempts remaining: 4');
        if (target == 'COMPLETED' && body['completionPin'] != completionPin) return _no(400, 'INVALID_COMPLETION_PIN', 'Invalid customer completion PIN. Attempts remaining: 4');
        b.status = target;
        if (target == 'COMPLETED') b.earnedPaise = b.subtotalPaise * 85 ~/ 100;
        return _ok({'booking': {'id': b.id, 'status': b.status, 'totalAmountPaise': b.totalPaise}});
      case 'collect-cash':
        // worker.controller.ts:8886-8903, cash-collection.controller.ts:560-690
        if (b.status != 'COMPLETED') return _no(400, 'INVALID_BOOKING_STATE', 'Cash can be confirmed only after the job is completed.');
        if (body['amountPaise'] != b.totalPaise) return _no(400, 'CASH_AMOUNT_MISMATCH', 'Cash collected must equal the amount due.');
        b.cashConfirmed = true;
        return _ok({'bookingId': b.id, 'amountPaise': b.totalPaise, 'status': 'CASH_SETTLED'});
      case 'checklist':
      case 'proof':
      case 'messages':
      case 'expenses':
      case 'material-requests':
      case 'extra-work-quotes':
        return _ok(<Object>[]);
    }
    return null;
  }

  // Mirrors getWorkerBalance's ledger credit, unsettled cash, and payout deductions.
  Map<String, int> _workerBalance() {
    final closed = bookings.values.where((b) =>
        b.workerId == workerProfileId && b.status == 'COMPLETED');
    final earned = closed.fold<int>(0, (sum, b) => sum + b.earnedPaise);
    final cash = closed.where((b) => !b.cashHandedIn)
        .fold<int>(0, (sum, b) => sum + b.totalPaise);
    int sumPayouts(Set<String> statuses) => workerPayouts
        .where((p) => statuses.contains(p['status']))
        .fold<int>(0, (sum, p) => sum + (p['amountPaise'] as int));
    final pending = sumPayouts({'REQUESTED', 'PROCESSING'});
    final paid = sumPayouts({'PAID'});
    final available = earned - cash - pending - paid;
    return {
      'totalEarnedPaise': earned,
      'cashHeldPaise': cash,
      'pendingPayoutPaise': pending,
      'totalWithdrawnPaise': paid,
      'availableBalancePaise': available < 0 ? 0 : available,
    };
  }

  // ---- Admin money and ops -------------------------------------------------

  /// What admins have credited to workers, in paise.
  int workerCreditPaise = 0;
  int founderLimitPaise = 100000;

  /// The gateway sends nothing back when an admin cancels.
  bool refundFails = false;
  final List<Map<String, dynamic>> approvals = [];
  List<String> failedAlertSources = [];
  bool configWritesRefused = false;

  Map<String, dynamic> _adminBooking(FakeBooking b) => {
        'id': b.id,
        'bookingReference': b.reference,
        'status': b.status,
        'workerId': b.workerId,
        'totalRupees': b.totalPaise / 100,
        'scheduledStartTime': b.start.toUtc().toIso8601String(),
        'customer': {'fullName': 'Rishi'},
        'payments': [
          if (b.paymentStatus == 'Paid') {'status': 'CAPTURED', 'amountPaise': b.totalPaise},
        ],
      };

  http.Response? _adminOps(String method, String path, List<String> s, Map<String, dynamic> body) {
    if (path == '/admin/bookings-center') return _ok([for (final b in bookings.values) _adminBooking(b)]);
    if (s.length >= 3 && s[1] == 'bookings-center') {
      final b = bookings[s[2]];
      if (s.length == 3) return b == null ? null : _ok(_adminBooking(b));
      if (s.length == 4 && s[3] == 'cancel' && b != null) {
        // bookings-command-center.controller.ts:766-890: the compensation is only logged
        if (const {'COMPLETED', 'CANCELLED'}.contains(b.status)) return _no(400, 'TERMINAL_STATE', 'Cannot cancel a ${b.status} booking');
        final refunded = b.paymentStatus == 'Paid' && body['refundChoice'] != 'NONE' && !refundFails ? refundPaise ?? b.totalPaise : 0;
        b.status = 'CANCELLED';
        return _ok({..._adminBooking(b), 'refundAmountPaise': refunded, 'workerCompensationPaise': body['workerCompensationPaise']});
      }
      return null;
    }
    // admin.controller.ts:4890-4925
    if (path == '/admin/financial-adjustments' && method == 'GET') {
      return adjustmentsUnreadable ? _no(403, 'FORBIDDEN', 'Finance only') : _ok(adjustments);
    }
    if (path == '/admin/financial-adjustments' && method == 'POST') {
      // admin.controller.ts:4925-5390
      final b = bookings[body['bookingId']];
      if (b == null) return _no(404, 'BOOKING_NOT_FOUND', 'Booking not found.');
      if (b.workerId != body['workerId']) return _no(409, 'WORKER_NOT_ON_BOOKING', 'This worker is not assigned to the booking.');
      final paise = body['amountPaise'] as int;
      if (paise > founderLimitPaise) {
        approvals.add({'id': 'APR-ADJ-${approvals.length + 1}', 'entityType': 'PAYOUT_ADJUSTMENT', 'actionType': body['type'], 'amountPaise': paise, 'amountRupees': 0, 'status': 'PENDING_APPROVAL', 'reason': body['reason']});
        return _json(202, {'success': true, 'pendingApproval': true, 'approvalId': approvals.last['id'], 'message': 'Routed to Tasks & Approvals for authorization.'});
      }
      workerCreditPaise += paise;
      return _ok({'id': 'adj-1', ...body}, 201);
    }
    if (path == '/admin/money-hub/refunds' && method == 'GET') return _ok(<Object>[]);
    // money-hub.controller.ts:340-430
    if (path == '/admin/money-hub/refunds/request' && method == 'POST') return _ok({'id': 'refund-1', ...body}, 201);
    // admin.routes.ts:1404-1580
    if (path == '/admin/approvals/requests') return _ok(approvals);
    if (s.length == 5 && s[1] == 'approvals' && s[4] == 'process') {
      if (body['decision'] == 'APPROVED') return _no(403, 'FOUNDER_APPROVAL_REQUIRED', 'This price change is over the founder approval limit. Only the founder can approve it.');
      approvals.firstWhere((a) => a['id'] == s[3])['status'] = 'REJECTED';
      return _ok({'status': 'REJECTED'});
    }
    if (path == '/admin/kyc/review-queue') {
      return _ok([
        {'id': 'doc-1', 'workerId': workerProfileId, 'workerName': 'Vikram Singh', 'documentType': 'AADHAAR', 'status': 'PENDING'},
      ]);
    }
    if (s.length == 3 && s[1] == 'kyc') return _no(409, 'KYC_ALREADY_DECIDED', 'This document was already decided.');
    if (path == '/admin/cash-collection/summary') return _ok({'totalCashInHandPaise': 34900});
    if (path == '/admin/cash-collection/workers') {
      return _ok([
        {'workerId': workerProfileId, 'workerName': 'Vikram Singh'},
      ]);
    }
    if (path == '/admin/audit-logs') return _ok([]);
    if (path == '/admin/alerts') return _ok({'alerts': <Object>[], 'failedSources': failedAlertSources});
    if (path == '/admin/diagnostics/pilot-health') return _ok({'info': {'support': {'openSos': 0}}, 'triggers': <Object>[]});
    if (path == '/admin/money-hub/overview') return _ok({'alerts': {'stuckPayments': 0}});
    if (path == '/admin/config-lifecycle') {
      return _ok([
        {'config_key': 'checkout_rules', 'version': 2, 'status': 'DRAFT', 'draft_values': {'codMaxAmount': 5000}},
      ]);
    }
    if (s.length == 4 && s[1] == 'config-lifecycle') {
      if (s[3] == 'history') return configWritesRefused ? _no(500, 'INTERNAL_SERVER_ERROR', 'History is unavailable.') : _ok([]);
      if (configWritesRefused) return _no(403, 'FORBIDDEN', 'Only the founder can change this.');
      return _ok({});
    }
    return null;
  }

  // ---- Admin --------------------------------------------------------------

  http.Response? _admin(String method, String path, List<String> s, Map<String, dynamic> body) {
    if (s.isEmpty || s[0] != 'admin') return null;
    if (path == '/admin/bookings') {
      // admin.controller.ts:463-475: these fields only
      return _ok([
        for (final b in bookings.values)
          {'id': b.id, 'bookingReference': b.reference, 'customerId': customerUserId, 'status': b.status, 'scheduledStartTime': b.start.toUtc().toIso8601String(), 'totalPaise': b.totalPaise, 'createdAt': DateTime.now().toUtc().toIso8601String()},
      ]);
    }
    if (path == '/admin/workers') {
      return _ok([
        {'id': workerProfileId, 'userId': workerUserId, 'fullName': 'Vikram Singh', 'verificationStatus': 'VERIFIED', 'ratingAvg': 4.8, 'totalJobs': 12},
      ]);
    }
    if (path == '/admin/dispatch/assign') {
      // admin.controller.ts:4503-4660
      if ('${body['reason'] ?? ''}'.length < 3) return _no(400, 'INVALID_INPUT', 'Valid bookingId, workerId, and a reason of at least 3 characters are required.');
      if (body['workerId'] != workerProfileId) return _no(404, 'WORKER_NOT_FOUND', 'Selected worker does not exist.');
      final b = bookings[body['bookingId']];
      if (b == null) return _no(404, 'BOOKING_NOT_FOUND', 'Target booking not found.');
      if (b.status != 'CONFIRMED' && b.status != 'ASSIGNING_WORKER') return _no(400, 'BOOKING_NOT_ASSIGNABLE', 'Booking is not in an assignable state.');
      b.status = 'ASSIGNED';
      b.workerId = workerProfileId;
      return _ok({'bookingId': b.id, 'workerId': workerProfileId, 'status': b.status});
    }
    if (s.length >= 2 && s[1] == 'disputes') {
      // admin.controller.ts:2249-2286 (list has no messages), 750-790 (detail), 795-858 (status)
      if (s.length == 2) {
        return _ok([
          for (final t in tickets) {...t, 'workerName': t['workerId'] == workerUserId ? 'Vikram Singh' : null, 'payoutHold': t['priority'] == 'HIGH'}..remove('messages'),
        ]);
      }
      final found = tickets.where((t) => t['id'] == s[2]);
      if (found.isEmpty) return _no(404, 'NOT_FOUND', 'Dispute ticket not found');
      if (s.length == 3) return _ok(found.first);
      final status = '${body['status']}';
      if (!const {'OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'}.contains(status)) return _no(400, 'INVALID_STATUS', 'Status must be OPEN, IN_PROGRESS, RESOLVED, or CLOSED');
      found.first['status'] = status;
      return _ok(found.first);
    }
    if (path == '/admin/incidents') return _ok(<Object>[]);
    final ops = _adminOps(method, path, s, body);
    if (ops != null) return ops;
    return null;
  }
}
