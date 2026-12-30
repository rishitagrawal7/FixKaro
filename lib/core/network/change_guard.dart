import 'dart:async';
import 'dart:math';

import 'api_client.dart';

/// One rule for every request that changes something (pay, refund, book, complete, ...), used by
/// both API clients, so no screen has to remember it:
/// * a second identical request while the first is on its way (a double tap) shares its answer;
/// * a repeat after an unanswered request carries the same key in the x-idempotency-key header. Only the
///   routes that read that header (bookings, payments, cash, payouts, warranty) replay instead of doing
///   it again; a route that reads a key from the body needs the screen to send one.
/// Nothing is ever re-sent on its own.
class ChangeGuard {
  ChangeGuard._();

  static const header = 'x-idempotency-key';

  /// How long an unanswered change keeps its key. After this the same request is a new one.
  static const keepUnanswered = Duration(minutes: 10);

  static final Map<String, Future<dynamic>> _running = {};
  static final Map<String, (String, DateTime)> _unanswered = {};
  static final Random _random = Random.secure();

  /// [target] names what is changed (who, method, address) and [body] how. [send] gets the key to use.
  static Future<dynamic> run(String target, String body, Future<dynamic> Function(String key) send) {
    final signature = '$target|$body';
    final running = _running[signature];
    if (running != null) return running;

    final now = DateTime.now();
    // A different change to the same thing also retires the older keys: after "move to 5pm", a repeat of
    // an earlier "move to 3pm" is a new request, not one for the server to replay
    _unanswered.removeWhere((other, v) =>
        now.difference(v.$2) > keepUnanswered || (other != signature && other.startsWith('$target|')));
    final key = _unanswered[signature]?.$1 ??
        // Not 1 << 32: that is 0 in JavaScript builds
        'fk-${now.microsecondsSinceEpoch.toRadixString(36)}-${_random.nextInt(0x7fffffff).toRadixString(36)}';

    final done = Completer<dynamic>();
    _running[signature] = done.future;
    send(key).then((value) {
      _unanswered.remove(signature);
      _running.remove(signature);
      done.complete(value);
    }, onError: (Object error, StackTrace stack) {
      if (error is ApiException && error.outcomeUnknown) {
        _unanswered[signature] = (key, DateTime.now());
      } else {
        _unanswered.remove(signature);
      }
      _running.remove(signature);
      done.completeError(error, stack);
    });
    return done.future;
  }

  /// Tests only: forget what is running and what went unanswered.
  static void reset() {
    _running.clear();
    _unanswered.clear();
  }
}
