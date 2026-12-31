import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'fake_backend.dart';

/// [FakeBackend] plus what the cross-app journeys need: failure injection, idempotency keys, and the
/// payout, payment-refund and support-ticket routes. Route rules are cited from backend/src.
enum Fault {
  /// The request never reaches the server, as a phone reports it (the web throws a ClientException).
  offline,

  /// The server answers 500 and changes nothing.
  serverError,

  /// The server does the work and the answer is lost (the phone sees a timeout).
  answerLost,

  /// The access token has expired: one 401, then the refresh works.
  expiredToken,
}

/// Text no screen may ever show.
const rawServerText = 'PrismaClientKnownRequestError RAW_SERVER_TEXT';

class JourneyBackend extends FakeBackend {
  Fault? _fault;
  bool _sticky = false;
  String _faultRoute = '';

  /// How often the injected fault was met: a test whose fault never fired proves nothing.
  int faultHits = 0;

  /// The next call ending in [route] ("POST /bookings", or just "/status" for any method) meets [fault].
  void inject(Fault fault, String route, {bool sticky = false}) {
    _sticky = sticky;
    _fault = fault;
    _faultRoute = route;
    faultHits = 0;
  }

  final Map<String, http.Response> _answered = {}; // by idempotency key
  final List<Map<String, dynamic>> payments = [];
  final List<Map<String, dynamic>> refunds = [];
  final List<Map<String, dynamic>> customerTickets = [];

  @override
  void reset() {
    super.reset();
    _fault = null;
    faultHits = 0;
    _answered.clear();
    payments.clear();
    refunds.clear();
    customerTickets.clear();
    settlements.clear();
    approvalsAsked = 0;
  }

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
  static http.Response _data(Object? data, [int status = 200]) => _json(status, {'success': true, 'data': data});
  static http.Response _refuse(int status, String code, String message) => _json(status, {
        'success': false,
        'error': {'code': code, 'message': message, 'requestId': 'req-test'},
      });

  @override
  Future<http.Response> handle(http.Request req) async {
    final call = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
    if (call == 'POST /auth/refresh') {
      calls.add(call);
      return _data({'accessToken': 'fresh-token', 'refreshToken': 'fresh-refresh'});
    }
    Fault? fault;
    final wanted = _faultRoute.split(' ');
    if (_fault != null && call.endsWith(wanted.last) && (wanted.length == 1 || call.startsWith('${wanted.first} '))) {
      fault = _fault;
      if (!_sticky) _fault = null;
      faultHits++;
    }
    switch (fault) {
      case Fault.offline:
        calls.add(call);
        throw const SocketException('Failed host lookup');
      case Fault.serverError:
        calls.add(call);
        return _refuse(500, 'INTERNAL_SERVER_ERROR', rawServerText);
      case Fault.expiredToken:
        calls.add(call);
        return _refuse(401, 'INVALID_TOKEN', rawServerText);
      case Fault.answerLost:
        await _route(req, call);
        throw http.ClientException('Connection closed before full header was received');
      case null:
        return _route(req, call);
    }
  }

  /// booking.controller.ts and worker.controller.ts:3350: a repeated idempotency key gets the first answer.
  Future<http.Response> _route(http.Request req, String call) async {
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    final key = req.headers['X-Idempotency-Key'] ?? req.headers['Idempotency-Key'] ?? body['idempotencyKey'] as String?;
    final scope = key == null || req.method != 'POST' ? null : '$call $key';
    final earlier = scope == null ? null : _answered[scope];
    if (earlier != null) {
      calls.add(call);
      return earlier;
    }
    final own = _own(req.method, req.url.path.replaceFirst('/api/v1', ''), body);
    final http.Response answer;
    if (own != null) {
      calls.add(call);
      for (final held in holds.entries) {
        if (call.endsWith(held.key)) await held.value.future;
      }
      if (down.any(call.endsWith)) throw http.ClientException('Connection closed before full header was received');
      answer = own;
    } else {
      answer = await super.handle(req);
    }
    if (scope != null && answer.statusCode < 300) _answered[scope] = answer;
    return answer;
  }

  final List<int> settlements = [];
  int approvalsAsked = 0;
  static const refundApprovalLimitPaise = 200000;
  int get _settled => settlements.fold(0, (sum, a) => sum + a);
  int get _cashInHand => bookings.values.where((b) => b.cashConfirmed).fold<int>(0, (sum, b) => sum + b.totalPaise) - _settled;

  Map<String, dynamic> addPayout(int amountPaise, {String status = 'REQUESTED'}) {
    final p = <String, dynamic>{
      'id': 'test-payout-${workerPayouts.length + 1}',
      'workerId': workerUserId,
      'amountPaise': amountPaise,
      'status': status,
      'providerReference': null,
      'failureReason': null,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    workerPayouts.add(p);
    return p;
  }

  Map<String, dynamic> addPayment(FakeBooking b) {
    final p = <String, dynamic>{
      'id': 'pay-${payments.length + 1}',
      'bookingId': b.id,
      'bookingReference': b.reference,
      'amountPaise': b.totalPaise,
      'status': 'CAPTURED',
      'method': 'UPI',
      'gatewayPaymentId': 'gw-1',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    payments.add(p);
    return p;
  }

  /// customer-booking-view.service.ts:22-50: a refunded online payment still counts as paid
  /// (worker-balance.service.ts:54), and the refund is its own object.
  @override
  Map<String, dynamic> customerView(FakeBooking b) {
    final view = super.customerView(b);
    if (!payments.any((p) => p['bookingId'] == b.id)) return view;
    final ids = [for (final p in payments) if (p['bookingId'] == b.id) p['id']];
    final back = refunds.where((r) => ids.contains(r['paymentId'])).fold<int>(0, (sum, r) => sum + (r['amountPaise'] as int));
    return {
      ...view,
      'amountDuePaise': 0,
      'paymentStatus': back > 0 && b.status == 'CANCELLED' ? 'Refunded' : 'Paid Online',
      'paymentMethod': 'Online',
      'refund': back > 0 ? {'amountPaise': back, 'status': 'PROCESSED'} : null,
    };
  }

  http.Response? _own(String method, String path, Map<String, dynamic> body) {
    final s = path.split('/').skip(1).toList();
    if (method == 'GET' && path == '/worker/payments/methods') return _data(<Object>[]);
    if (method == 'GET' && path == '/worker/payouts/eligibility') return _data({'code': 'OK'});
    // worker.controller.ts:1807-1850: nothing is due on a job paid online
    if (method == 'GET' && s.length == 3 && s[0] == 'worker' && s[1] == 'jobs' && payments.any((p) => p['bookingId'] == s[2])) {
      return _data({...workerView(bookings[s[2]]!), 'paymentStatus': 'PAID_ONLINE', 'cashDuePaise': 0, 'timeline': <Object>[]});
    }
    // cash-collection.controller.ts:20-330: cash in hand = confirmed cash less what was settled
    if (method == 'GET' && path == '/admin/cash-collection/summary') {
      return _data({'totalCashInHandPaise': _cashInHand, 'totalCollectedPaise': _cashInHand + _settled, 'totalSettledPaise': _settled, 'atRiskWorkersCount': 0});
    }
    if (method == 'GET' && path == '/admin/cash-collection/workers') {
      return _data([
        {'workerId': workerProfileId, 'workerName': 'Vikram Singh', 'cashInHandPaise': _cashInHand, 'totalCollectedPaise': _cashInHand + _settled, 'collectionsCount': 1},
      ]);
    }
    if (method == 'POST' && path == '/admin/cash-collection/settle') {
      final paise = body['amountPaise'] as int;
      if (paise > _cashInHand) return _refuse(400, 'OVER_SETTLEMENT', 'Settle amount cannot exceed Cash In Hand');
      settlements.add(paise);
      // The worker's balance counts a job's cash until it is handed in
      if (_cashInHand == 0) {
        for (final b in bookings.values) {
          if (b.cashConfirmed) b.cashHandedIn = true;
        }
      }
      return _data({'id': 'set-${settlements.length}', 'amountPaise': paise}, 201);
    }
    if (method == 'GET' && path == '/admin/support-safety/canned-replies') return _data(<Object>[]);
    // admin.controller.ts:2590-2700
    if (method == 'GET' && path == '/admin/payouts') {
      return _data([for (final p in workerPayouts) {...p, 'workerName': 'Vikram Singh'}]);
    }
    if (method == 'PATCH' && path.startsWith('/admin/payouts/') && path.endsWith('/status')) {
      final found = workerPayouts.where((p) => p['id'] == s[2]);
      if (found.isEmpty) return _refuse(404, 'NOT_FOUND', 'Payout record not found.');
      final p = found.first, status = '${body['status']}', utr = '${body['utrNumber'] ?? ''}'.trim();
      if (const {'PAID', 'FAILED', 'CANCELLED'}.contains(p['status'])) {
        return _refuse(409, 'INVALID_STATUS_TRANSITION', 'Cannot change status of a ${p['status']} payout.');
      }
      if (status == 'PAID' && utr.length < 6) return _refuse(400, 'UTR_REQUIRED', 'Enter the bank UTR to mark a payout paid.');
      p['status'] = status;
      if (status == 'PAID') p['providerReference'] = utr;
      return _data({...p});
    }
    // admin.controller.ts:4578-4600: the same worker again is a 200, a taken booking a 409
    if (method == 'POST' && path == '/admin/dispatch/assign') {
      final b = bookings[body['bookingId']];
      if (b != null && b.status == 'ASSIGNED' && b.workerId != null) {
        return b.workerId == body['workerId']
            ? _data({'bookingId': b.id, 'workerId': b.workerId, 'status': b.status})
            : _refuse(409, 'BOOKING_ALREADY_ASSIGNED', 'This booking already has a professional.');
      }
      return null;
    }
    // admin.controller.ts:2300-2430
    if (method == 'GET' && path == '/admin/payments') return _data(payments);
    if (method == 'GET' && path == '/admin/reconciliation/daily') return _data(<String, Object>{});
    if (method == 'POST' && s.length == 4 && s[0] == 'admin' && s[1] == 'payments' && s[3] == 'refund') {
      final found = payments.where((p) => p['id'] == s[2]);
      if (found.isEmpty) return _refuse(404, 'NOT_FOUND', 'Payment not found.');
      final p = found.first, paise = body['amountPaise'] as int;
      final already = refunds.where((r) => r['paymentId'] == p['id']).fold<int>(0, (sum, r) => sum + (r['amountPaise'] as int));
      if (already + paise > (p['amountPaise'] as int)) {
        return _refuse(400, 'OVER_REFUND_ERROR', 'Refund amount exceeds what is left on this payment.');
      }
      // Over the approval limit: 202, nothing is refunded (admin.controller.ts:2384-2432)
      // (the second ask finds the approval already waiting, and that reply carries no data)
      if (paise > refundApprovalLimitPaise) {
        final waiting = approvalsAsked++ > 0;
        return _json(202, {
          'success': true,
          'pendingApproval': true,
          'approvalId': 'APR-REF-1',
          if (!waiting) 'data': {'approvalId': 'APR-REF-1', 'paymentId': p['id'], 'amountPaise': paise, 'status': 'PENDING_APPROVAL'},
        });
      }
      refunds.add({'id': 'rf-${refunds.length + 1}', 'paymentId': p['id'], 'amountPaise': paise, 'status': 'PROCESSED'});
      p['status'] = 'REFUNDED';
        return _data(refunds.last);
    }
    // customer-support.controller.ts:40-145 (agentNotes are the answer the customer sees)
    if (path == '/customer/support/tickets') {
      if (method == 'GET') return _data({'tickets': customerTickets, 'total': customerTickets.length});
      final t = <String, dynamic>{
        'id': 'cccccccc-0000-4000-8000-00000000000${customerTickets.length + 1}',
        'customerId': customerUserId,
        'category': body['category'],
        'subject': body['subject'],
        'description': body['description'],
        'bookingId': body['bookingId'],
        'status': 'OPEN',
        'priority': 'MEDIUM',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      customerTickets.add(t);
      return _data({'ticket': t}, 201);
    }
    // support-safety.controller.ts:72-290
    if (method == 'GET' && path == '/admin/support-safety/tickets') return _data(customerTickets);
    if (method == 'POST' && s.length == 5 && s[1] == 'support-safety' && s[4] == 'resolve') {
      if ('${body['agentNotes'] ?? ''}'.length < 2 || '${body['reason'] ?? ''}'.length < 5) {
        return _refuse(400, 'VALIDATION_ERROR', 'Mandatory reason required to resolve ticket');
      }
      final found = customerTickets.where((t) => t['id'] == s[3]);
      if (found.isEmpty) return _refuse(404, 'NOT_FOUND', 'Ticket not found');
      found.first
        ..['status'] = 'RESOLVED'
        ..['agentNotes'] = body['agentNotes'];
      return _data(found.first);
    }
    return null;
  }
}
