import 'dart:async';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/auth_repository.dart';

/// Server flag that shows "Log in with QR" on the website and the scanner entry in the app. Off (or unknown) hides both.
const qrWebFlagKey = 'login_qr_web_enabled';

/// What the QR carries: `fixkaro-qr:1:<pairing id>:<secret>`. Anything else is not ours.
class QrPayload {
  const QrPayload(this.pairingId, this.secret);
  final String pairingId;
  final String secret;

  static final _part = RegExp(r'^[A-Za-z0-9_-]{20,80}$');

  static QrPayload? parse(String? raw) {
    if (raw == null) return null;
    final parts = raw.trim().split(':');
    if (parts.length != 4 || parts[0] != 'fixkaro-qr' || parts[1] != '1') return null;
    if (!_part.hasMatch(parts[2]) || !_part.hasMatch(parts[3])) return null;
    return QrPayload(parts[2], parts[3]);
  }
}

/// The server calls the web side needs, replaceable in tests.
abstract class QrWebApi {
  Future<Map<String, dynamic>> createPairing();
  Future<Map<String, dynamic>> poll({required String pairingId, required String pollSecret});
}

class HttpQrWebApi implements QrWebApi {
  @override
  Future<Map<String, dynamic>> createPairing() async =>
      (await ApiClient().post(ApiConfig.qrPairings, body: <String, dynamic>{})) as Map<String, dynamic>;

  @override
  Future<Map<String, dynamic>> poll({required String pairingId, required String pollSecret}) async =>
      (await ApiClient().post(ApiConfig.qrPoll, body: {'pairingId': pairingId, 'pollSecret': pollSecret})) as Map<String, dynamic>;
}

enum QrWebState { idle, waiting, expired, signedIn, failed }

/// The website's side: ask for a pairing, show it, check in about every 2 seconds, and sign in on approval.
class QrWebLoginController {
  QrWebLoginController({QrWebApi? api, this.pollEvery = const Duration(seconds: 2), Future<void> Function(Map<String, dynamic>)? signIn})
      : _api = api ?? HttpQrWebApi(),
        _signIn = signIn ?? ((data) async => AuthRepository.instance.signInWithServerSession(data));

  final QrWebApi _api;
  final Duration pollEvery;
  final Future<void> Function(Map<String, dynamic>) _signIn;

  QrWebState state = QrWebState.idle;
  String? qrData;
  String? matchCode;
  DateTime? expiresAt;
  void Function()? onChange;

  String? _pairingId;
  String? _pollSecret;
  Timer? _timer;
  bool _polling = false;

  void _set(QrWebState next) {
    state = next;
    onChange?.call();
  }

  /// Starts (or restarts) a pairing.
  Future<void> start() async {
    _timer?.cancel();
    try {
      final data = await _api.createPairing();
      _pairingId = (data['qrPayload'] as String).split(':')[2];
      _pollSecret = data['pollSecret'] as String;
      qrData = data['qrPayload'] as String;
      matchCode = data['matchCode'] as String;
      expiresAt = DateTime.now().add(Duration(seconds: (data['expiresInSeconds'] as num?)?.toInt() ?? 120));
      _set(QrWebState.waiting);
      _timer = Timer.periodic(pollEvery, (_) => _check());
    } catch (_) {
      _set(QrWebState.failed);
    }
  }

  Future<void> _check() async {
    if (_polling || state != QrWebState.waiting) return;
    _polling = true;
    try {
      final data = await _api.poll(pairingId: _pairingId!, pollSecret: _pollSecret!);
      switch (data['status']) {
        case 'APPROVED':
          _timer?.cancel();
          await _signIn(data);
          _set(QrWebState.signedIn);
        case 'EXPIRED':
          _timer?.cancel();
          _set(QrWebState.expired);
        default:
          break; // PENDING: keep waiting
      }
    } on ApiException catch (e) {
      // Too many checks at once is not a failure: the next one will do
      if (e.statusCode != 429) {
        _timer?.cancel();
        _set(QrWebState.failed);
      }
    } catch (_) {
      // A dropped connection: the next check tries again until the pairing expires
    } finally {
      _polling = false;
    }
    if (expiresAt != null && DateTime.now().isAfter(expiresAt!) && state == QrWebState.waiting) {
      _timer?.cancel();
      _set(QrWebState.expired);
    }
  }

  void dispose() {
    _timer?.cancel();
    onChange = null;
  }
}

/// The app's side: what the person is asked to approve, and the approval itself.
abstract class QrAppApi {
  Future<Map<String, dynamic>> preview(QrPayload payload);
  Future<void> approve(QrPayload payload, String code);
}

class HttpQrAppApi implements QrAppApi {
  @override
  Future<Map<String, dynamic>> preview(QrPayload payload) async =>
      (await ApiClient().post(ApiConfig.qrPreview, body: {'pairingId': payload.pairingId, 'secret': payload.secret})) as Map<String, dynamic>;

  @override
  Future<void> approve(QrPayload payload, String code) async {
    await ApiClient().post(ApiConfig.qrApprove, body: {'pairingId': payload.pairingId, 'secret': payload.secret, 'code': code});
  }
}
