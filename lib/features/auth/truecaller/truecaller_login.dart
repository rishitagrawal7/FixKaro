import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:truecaller_sdk/truecaller_sdk.dart';

import '../../../core/network/api_client.dart';

/// Server flag that switches the button on. Off (or unknown) means it is not shown.
const truecallerFlagKey = 'login_truecaller_enabled';

/// What the Truecaller SDK says about this phone.
enum TruecallerSdkStatus {
  /// Truecaller is installed and signed in, so 1-tap can work.
  usable,

  /// Truecaller is missing, signed out, or this phone is not supported.
  notUsable,

  /// The SDK itself failed to start (for example the client ID is not set up yet).
  error,
}

sealed class TruecallerAuthResult {
  const TruecallerAuthResult();
}

class TruecallerAuthSuccess extends TruecallerAuthResult {
  const TruecallerAuthSuccess({required this.authorizationCode, required this.state, required this.codeVerifier});
  final String authorizationCode;
  final String state;
  final String codeVerifier;
}

/// The person closed or declined the Truecaller screen.
class TruecallerAuthCancelled extends TruecallerAuthResult {
  const TruecallerAuthCancelled();
}

class TruecallerAuthNotUsable extends TruecallerAuthResult {
  const TruecallerAuthNotUsable();
}

class TruecallerAuthFailure extends TruecallerAuthResult {
  const TruecallerAuthFailure([this.code]);
  final int? code;
}

/// The part of the plugin the login needs, so everything else can be tested without a phone.
abstract class TruecallerGateway {
  Future<TruecallerSdkStatus> status();
  Future<TruecallerAuthResult> authorize({required String state});
}

/// Truecaller's error codes: declined by the person (2, 11, 14), Truecaller missing or phone not supported (5, 16).
TruecallerAuthResult mapTruecallerError(int code) {
  const cancelled = {2, 11, 14};
  const notUsable = {5, 16};
  if (cancelled.contains(code)) return const TruecallerAuthCancelled();
  if (notUsable.contains(code)) return const TruecallerAuthNotUsable();
  return TruecallerAuthFailure(code);
}

/// The real SDK, 1-tap only: no phone-state or call-log permission, no drop call.
class TcSdkGateway implements TruecallerGateway {
  bool _initialised = false;

  Future<void> _init() async {
    if (_initialised) return;
    await TcSdk.initializeSDK(sdkOption: TcSdkOptions.OPTION_VERIFY_ONLY_TC_USERS);
    _initialised = true;
  }

  @override
  Future<TruecallerSdkStatus> status() async {
    try {
      await _init();
      final usable = await TcSdk.isOAuthFlowUsable;
      return usable == true ? TruecallerSdkStatus.usable : TruecallerSdkStatus.notUsable;
    } catch (e) {
      debugPrint('Truecaller SDK status failed: ${e.runtimeType}');
      return TruecallerSdkStatus.error;
    }
  }

  @override
  Future<TruecallerAuthResult> authorize({required String state}) async {
    final done = Completer<TruecallerAuthResult>();
    StreamSubscription<TcSdkCallback>? sub;
    try {
      await _init();
      final verifier = await TcSdk.generateRandomCodeVerifier as String;
      final challenge = await TcSdk.generateCodeChallenge(verifier) as String?;
      if (challenge == null) return const TruecallerAuthNotUsable();
      sub = TcSdk.streamCallbackData.listen((callback) {
        if (done.isCompleted) return;
        switch (callback.result) {
          case TcSdkCallbackResult.success:
            final data = callback.tcOAuthData;
            done.complete(data == null
                ? const TruecallerAuthFailure()
                : TruecallerAuthSuccess(authorizationCode: data.authorizationCode, state: data.state, codeVerifier: verifier));
          case TcSdkCallbackResult.failure:
            final error = callback.error;
            done.complete(error == null ? const TruecallerAuthFailure() : mapTruecallerError(error.code));
          case TcSdkCallbackResult.verification:
            // Only for the manual (call/OTP) flow, which this app does not use
            done.complete(const TruecallerAuthNotUsable());
          default:
            done.complete(const TruecallerAuthFailure());
        }
      });
      await TcSdk.setOAuthState(state);
      await TcSdk.setOAuthScopes(['openid', 'phone']);
      await TcSdk.setCodeChallenge(challenge);
      await TcSdk.getAuthorizationCode;
      return await done.future.timeout(const Duration(minutes: 3), onTimeout: () => const TruecallerAuthCancelled());
    } catch (e) {
      debugPrint('Truecaller authorize failed: ${e.runtimeType}');
      return const TruecallerAuthFailure();
    } finally {
      await sub?.cancel();
    }
  }
}

sealed class TruecallerLoginOutcome {
  const TruecallerLoginOutcome();
}

class TruecallerSignedIn extends TruecallerLoginOutcome {
  const TruecallerSignedIn();
}

class TruecallerCancelled extends TruecallerLoginOutcome {
  const TruecallerCancelled();
}

class TruecallerNoNetwork extends TruecallerLoginOutcome {
  const TruecallerNoNetwork();
}

class TruecallerSdkFailed extends TruecallerLoginOutcome {
  const TruecallerSdkFailed();
}

class TruecallerNotInstalled extends TruecallerLoginOutcome {
  const TruecallerNotInstalled();
}

/// The number already belongs to a customer account, so it cannot be used in the professional app.
class TruecallerNumberIsCustomer extends TruecallerLoginOutcome {
  const TruecallerNumberIsCustomer();
}

/// The number already belongs to a professional account, so it cannot be used in the customer app.
class TruecallerNumberIsWorker extends TruecallerLoginOutcome {
  const TruecallerNumberIsWorker();
}

/// Truecaller or our server could not verify the number.
class TruecallerRejected extends TruecallerLoginOutcome {
  const TruecallerRejected();
}

/// Truecaller did not answer our server in time (HTTP 503 TRUECALLER_UNAVAILABLE). Not a refusal:
/// the person can try again after [retryAfterSeconds] or use OTP.
class TruecallerUnavailable extends TruecallerLoginOutcome {
  const TruecallerUnavailable({this.retryAfterSeconds});

  /// From the server's Retry-After header; null when it sent none.
  final int? retryAfterSeconds;
}

bool _isTruecallerOutage(Object error) => error is ApiException && error.code == 'TRUECALLER_UNAVAILABLE';

bool _isNetworkFailure(Object error) =>
    error is ApiException && (error.code == 'NETWORK_ERROR' || error.code == 'NETWORK_TIMEOUT' || error.code == 'NO_INTERNET');

/// One 1-tap attempt: our server's state, the Truecaller screen, then our server's check.
/// The app only ever passes on what Truecaller gave it; the phone number comes from the server.
class TruecallerLoginFlow {
  TruecallerLoginFlow({required this.gateway, required this.fetchState, required this.verify});

  final TruecallerGateway gateway;
  final Future<String> Function() fetchState;

  /// Sends the code to our server and signs in with the answer. Throws [ApiException] on refusal.
  final Future<void> Function({required String authorizationCode, required String state, required String codeVerifier}) verify;

  Future<TruecallerLoginOutcome> run() async {
    final String state;
    try {
      state = await fetchState();
    } catch (e) {
      return _isNetworkFailure(e) ? const TruecallerNoNetwork() : const TruecallerSdkFailed();
    }
    final result = await gateway.authorize(state: state);
    switch (result) {
      case TruecallerAuthCancelled():
        return const TruecallerCancelled();
      case TruecallerAuthNotUsable():
        return const TruecallerNotInstalled();
      case TruecallerAuthFailure():
        return const TruecallerSdkFailed();
      case TruecallerAuthSuccess():
        // Truecaller must hand back the state we gave it, or this answer is not for this attempt
        if (result.state != state) return const TruecallerSdkFailed();
        try {
          await verify(authorizationCode: result.authorizationCode, state: result.state, codeVerifier: result.codeVerifier);
          return const TruecallerSignedIn();
        } catch (e) {
          if (_isNetworkFailure(e)) return const TruecallerNoNetwork();
          if (_isTruecallerOutage(e)) return TruecallerUnavailable(retryAfterSeconds: (e as ApiException).retryAfterSeconds);
          if (e is ApiException && e.code == 'PHONE_REGISTERED_AS_CUSTOMER') return const TruecallerNumberIsCustomer();
          if (e is ApiException && e.code == 'PHONE_REGISTERED_AS_WORKER') return const TruecallerNumberIsWorker();
          return const TruecallerRejected();
        }
    }
  }
}
