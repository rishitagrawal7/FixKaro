import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../services/storage_service.dart';

/// Asks the person to confirm it is them (Truecaller 1-tap or an OTP) and returns the server's
/// one-use proof, or null when they back out. Set once at app start by the app that has a screen to show.
typedef StepUpPrompt = Future<String?> Function(String purpose, {required bool worker});

/// The server asks for a fresh confirmation (only while login_step_up_enabled is on) by answering a
/// sensitive request with 403 STEP_UP_REQUIRED or STEP_UP_INVALID. The API clients then ask here,
/// and send the same request again once with the proof. With the flag off nothing here ever runs.
class StepUpCoordinator {
  StepUpCoordinator._();

  static const requiredCode = 'STEP_UP_REQUIRED';
  static const invalidCode = 'STEP_UP_INVALID';
  static const proofHeader = 'x-step-up-proof';

  static StepUpPrompt? prompt;

  static const _zoneKey = #fixkaroStepUpProof;

  /// The proof for the retry being sent right now, visible only to code running inside that retry
  /// (not to other requests going out at the same time).
  static String? get activeProof => Zone.current[_zoneKey] as String?;

  /// Runs [send] so that every request it builds carries [proof].
  static Future<T> withProof<T>(String proof, Future<T> Function() send) =>
      runZoned(send, zoneValues: {_zoneKey: proof});

  static final Map<String, Future<String?>> _asking = {};

  static bool isStepUpError(String code) => code == requiredCode || code == invalidCode;

  /// One prompt per purpose at a time, even if two requests fail together.
  static Future<String?> obtain(String? purpose, {required bool worker}) {
    final ask = prompt;
    if (ask == null || purpose == null || purpose.isEmpty) return Future.value(null);
    final key = '${worker ? 'w' : 'c'}:$purpose';
    return _asking[key] ??= ask(purpose, worker: worker).whenComplete(() {
      // A block, not an arrow: returning the removed future would make it wait for itself
      _asking.remove(key);
    });
  }
}

/// A name for this install, kept on the device: the server remembers it with the session, so the
/// person can see "where am I signed in" and a refresh from some other device is treated as a new sign-in.
class DeviceIdentity {
  DeviceIdentity._();

  static const _key = 'device_install_id';
  static String? _cached;

  static String id(FixKaroStorageService storage) {
    final cached = _cached ?? storage.getString(_key);
    if (cached != null && cached.length >= 8) return _cached = cached;
    final random = Random.secure();
    final noise = List.generate(4, (_) => random.nextInt(1 << 30).toRadixString(36)).join();
    final fresh = 'fk-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-$noise';
    _cached = fresh;
    unawaited(storage.setString(_key, fresh));
    return fresh;
  }

  static String label() {
    if (kIsWeb) return 'Web browser';
    try {
      return '${Platform.operatingSystem} app';
    } catch (_) {
      return 'Mobile app';
    }
  }

  static Map<String, String> headers(FixKaroStorageService storage) => {
        'x-device-id': id(storage),
        'x-device-label': label(),
      };
}
