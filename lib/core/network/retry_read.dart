import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Waits before the second and third try of a read. Tests set these to zero.
List<Duration> readRetryDelays = const [Duration(milliseconds: 500), Duration(milliseconds: 1500)];

/// Sends a read (GET), trying again with backoff when the network or a gateway failed.
/// Only for reads: a request that changes something is never sent twice, because it may have gone through.
/// A timeout is tried once more only, so a spinner on slow 3G still ends.
Future<http.Response> sendRead(Future<http.Response> Function() send, Duration timeout) async {
  var timeouts = 0;
  for (var attempt = 0;; attempt++) {
    final last = attempt >= readRetryDelays.length;
    try {
      final response = await send().timeout(timeout);
      final gateway = response.statusCode == 502 ||
          response.statusCode == 504 ||
          (response.statusCode == 503 && !response.headers.containsKey('retry-after'));
      if (!gateway || last) return response;
    } on TimeoutException {
      if (last || ++timeouts > 1) rethrow;
    } on Exception {
      // Socket and client errors: the connection dropped
      if (last) rethrow;
    }
    if (readRetryDelays[attempt] > Duration.zero) await Future<void>.delayed(readRetryDelays[attempt]);
  }
}

/// True only when the connection was never made (DNS or connect failure), so nothing reached the server.
/// package:http reports a reset after the request left as a [SocketException] too: that one is not proof.
bool neverSent(SocketException e) {
  final text = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
  return const ['failed host lookup', 'connection refused', 'network is unreachable', 'no route to host'].any(text.contains);
}

/// A gateway gave up on a change: the server behind it may still have done it. GATEWAY_ERROR is the
/// server's own answer that the payment provider refused.
bool gatewayLeftUnknown(int statusCode, String code) =>
    (statusCode == 502 || statusCode == 504) && code != 'GATEWAY_ERROR';

/// POSTs that only ask a question, and uploads: not getting an answer changes nothing the person must check.
final RegExp _harmlessPost = RegExp(r'/(quote|check-eligibility|validate|preview|refresh)(\?|$)|/uploads/');

/// True when an unanswered request to [url] may still have changed something on the server.
bool mayHaveChanged(String url) => !_harmlessPost.hasMatch(url);
