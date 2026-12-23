import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/feature_flag_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../worker/data/worker_repository.dart';
import '../truecaller/truecaller_login.dart';

/// The server calls the step-up needs, the same for both apps.
abstract class StepUpApi {
  Future<String> truecallerState(String purpose);
  Future<String> truecallerVerify({required String purpose, required String authorizationCode, required String state, required String codeVerifier});
  Future<void> otpRequest(String purpose);
  Future<String> otpVerify(String purpose, String otp);
}

class _CustomerStepUpApi implements StepUpApi {
  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async =>
      (await ApiClient().post(url, body: body)) as Map<String, dynamic>;

  @override
  Future<String> truecallerState(String purpose) async => (await _post(ApiConfig.stepUpTruecallerState, {'purpose': purpose}))['state'] as String;

  @override
  Future<String> truecallerVerify({required String purpose, required String authorizationCode, required String state, required String codeVerifier}) async =>
      (await _post(ApiConfig.stepUpTruecallerVerify, {'purpose': purpose, 'authorizationCode': authorizationCode, 'state': state, 'codeVerifier': codeVerifier}))['proof'] as String;

  @override
  Future<void> otpRequest(String purpose) async => _post(ApiConfig.stepUpOtpRequest, {'purpose': purpose});

  @override
  Future<String> otpVerify(String purpose, String otp) async => (await _post(ApiConfig.stepUpOtpVerify, {'purpose': purpose, 'otp': otp}))['proof'] as String;
}

class _WorkerStepUpApi implements StepUpApi {
  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) => WorkerRepository.instance.stepUpPost(url, body);

  @override
  Future<String> truecallerState(String purpose) async => (await _post(ApiConfig.stepUpTruecallerState, {'purpose': purpose}))['state'] as String;

  @override
  Future<String> truecallerVerify({required String purpose, required String authorizationCode, required String state, required String codeVerifier}) async =>
      (await _post(ApiConfig.stepUpTruecallerVerify, {'purpose': purpose, 'authorizationCode': authorizationCode, 'state': state, 'codeVerifier': codeVerifier}))['proof'] as String;

  @override
  Future<void> otpRequest(String purpose) async => _post(ApiConfig.stepUpOtpRequest, {'purpose': purpose});

  @override
  Future<String> otpVerify(String purpose, String otp) async => (await _post(ApiConfig.stepUpOtpVerify, {'purpose': purpose, 'otp': otp}))['proof'] as String;
}

/// Shows the confirmation dialog on top of whatever screen is open and returns the proof, or null if the person backs out.
Future<String?> promptStepUp(String purpose, {required bool worker}) async {
  final context = FixKaroApp.navigatorKey.currentContext;
  if (context == null) return null;
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => StepUpDialog(purpose: purpose, api: worker ? _WorkerStepUpApi() : _CustomerStepUpApi(), gateway: TcSdkGateway()),
  );
}

/// "Confirm it is you": Truecaller 1-tap where it can work, an OTP to the account's own number always offered.
class StepUpDialog extends StatefulWidget {
  const StepUpDialog({super.key, required this.purpose, required this.api, required this.gateway});

  final String purpose;
  final StepUpApi api;
  final TruecallerGateway gateway;

  @override
  State<StepUpDialog> createState() => _StepUpDialogState();
}

class _StepUpDialogState extends State<StepUpDialog> {
  final _otp = TextEditingController();
  TruecallerSdkStatus? _status;
  bool _busy = false;
  bool _otpSent = false;
  String? _error;

  bool get _truecallerAllowed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && FeatureFlagService.instance.isEnabled(truecallerFlagKey, defaultValue: false);

  @override
  void initState() {
    super.initState();
    if (_truecallerAllowed) {
      widget.gateway.status().then((s) {
        if (mounted) setState(() => _status = s);
      });
    }
  }

  @override
  void dispose() {
    _otp.dispose();
    super.dispose();
  }

  String _bodyKey() => switch (widget.purpose) {
        'BANK' => 'step_up.body_bank',
        'PAYOUT' => 'step_up.body_payout',
        _ => 'step_up.body_delete',
      };

  Future<void> _truecaller() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? proof;
    final flow = TruecallerLoginFlow(
      gateway: widget.gateway,
      fetchState: () => widget.api.truecallerState(widget.purpose),
      verify: ({required authorizationCode, required state, required codeVerifier}) async {
        proof = await widget.api.truecallerVerify(
            purpose: widget.purpose, authorizationCode: authorizationCode, state: state, codeVerifier: codeVerifier);
      },
    );
    final outcome = await flow.run();
    if (!mounted) return;
    if (outcome is TruecallerSignedIn && proof != null) {
      Navigator.of(context).pop(proof);
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (outcome) {
        TruecallerCancelled() => 'truecaller.cancelled',
        TruecallerNoNetwork() => 'truecaller.no_network',
        TruecallerSdkFailed() => 'truecaller.sdk_failure',
        TruecallerNotInstalled() => 'truecaller.not_available',
        // Step-up verify also answers 503 when Truecaller is down: that is not "could not confirm"
        TruecallerUnavailable() => 'truecaller.unavailable',
        _ => 'step_up.truecaller_failed',
      };
    });
  }

  Future<void> _sendOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.otpRequest(widget.purpose);
      if (mounted) setState(() => _otpSent = true);
    } catch (e) {
      if (mounted) _error = _fromError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final proof = await widget.api.otpVerify(widget.purpose, _otp.text.trim());
      if (mounted) Navigator.of(context).pop(proof);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _fromError(e);
        });
      }
    }
  }

  /// A message key for the error, never the server's raw text.
  String _fromError(Object e) {
    if (e is ApiException) {
      if (e.code == 'STEP_UP_OTP_UNAVAILABLE') return 'step_up.otp_unavailable';
      if (e.code == 'INVALID_OTP' || e.code == 'OTP_EXPIRED_OR_INVALID' || e.code == 'MAX_ATTEMPTS_EXCEEDED') return 'step_up.otp_wrong';
      if (e.code == 'TOO_MANY_REQUESTS' || e.code == 'OTP_RESEND_COOLDOWN') return 'step_up.too_many';
    }
    return 'step_up.generic_error';
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return AlertDialog(
      key: const Key('step_up_dialog'),
      title: Text(tr('step_up.title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr(_bodyKey()), key: const Key('step_up_body')),
            const SizedBox(height: 12),
            if (_truecallerAllowed && status == TruecallerSdkStatus.usable)
              OutlinedButton.icon(
                key: const Key('step_up_truecaller_btn'),
                onPressed: _busy ? null : _truecaller,
                icon: const Icon(Icons.verified_user_outlined, size: 18),
                label: Text(tr('step_up.truecaller_btn')),
              ),
            if (_truecallerAllowed && status != null && status != TruecallerSdkStatus.usable)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(tr('truecaller.not_available'), key: const Key('step_up_truecaller_unavailable'), style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
              ),
            if (!_otpSent)
              TextButton(key: const Key('step_up_send_otp_btn'), onPressed: _busy ? null : _sendOtp, child: Text(tr('step_up.otp_btn')))
            else ...[
              TextField(
                key: const Key('step_up_otp_field'),
                controller: _otp,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(labelText: tr('step_up.otp_hint')),
              ),
              FilledButton(key: const Key('step_up_confirm_btn'), onPressed: _busy ? null : _confirmOtp, child: Text(tr('step_up.confirm'))),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr(_error!), key: const Key('step_up_error'), style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.errorRose)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const Key('step_up_cancel_btn'), onPressed: _busy ? null : () => Navigator.of(context).pop(null), child: Text(tr('step_up.cancel'))),
      ],
    );
  }
}
