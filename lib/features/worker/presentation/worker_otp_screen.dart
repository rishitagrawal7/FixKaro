import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../domain/worker_validators.dart';
import 'worker_main_navigation.dart';
import 'worker_registration_screen.dart';
import '../../../core/services/localization_service.dart';

/// Why a worker's OTP sign-in failed, in their language (TG-29): not every failure is a wrong code.
String otpFailureMessage(String? code, int? statusCode, {String fallback = 'worker.otp.invalid_otp_please_try'}) {
  if (code == 'PHONE_REGISTERED_AS_CUSTOMER') return tr('worker.otp.registered_as_customer');
  // Today's cap: waiting a few minutes does not help, so say "tomorrow"
  if (code == 'DAILY_OTP_LIMIT') return tr('worker.otp.daily_limit');
  if (statusCode == 429 || const {'TOO_MANY_REQUESTS', 'RATE_LIMIT_EXCEEDED', 'MAX_ATTEMPTS_EXCEEDED'}.contains(code)) {
    return tr('worker.otp.too_many_tries');
  }
  if (statusCode == 0 || statusCode == 408) return tr('worker.otp.no_internet');
  return tr(fallback);
}

class WorkerOtpScreen extends StatefulWidget {
  const WorkerOtpScreen({super.key, required this.phone, this.repository});

  final String phone;

  /// Tests pass a repository with a fake server; the app uses the shared one.
  final WorkerRepository? repository;

  @override
  State<WorkerOtpScreen> createState() => _WorkerOtpScreenState();
}

class _WorkerOtpScreenState extends State<WorkerOtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _otpController = TextEditingController();

  bool _isLoading = false;
  bool _isResending = false;
  String? _errorMessage;
  int _resendSeconds = 30;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _resendSeconds = 0);
      } else if (mounted) {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _handleVerify() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = widget.repository ?? WorkerRepository.instance;
      final success = await repo.verifyOtp(
        phone: widget.phone,
        otp: _otpController.text.trim(),
      );

      if (!mounted) return;

      if (!success) {
        setState(() {
          // A customer's number is told so, rather than "invalid OTP"
          _errorMessage = otpFailureMessage(repo.lastLoginErrorCode, repo.lastLoginError?.statusCode);
          _isLoading = false;
        });
        return;
      }

      if (repo.isRegistered) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const WorkerMainNavigation()),
          (_) => false,
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => WorkerRegistrationScreen(phone: widget.phone),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = tr('worker.otp.verification_failed_please_try');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleResend() async {
    if (_resendSeconds > 0 || _isResending) return;

    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    final repo = widget.repository ?? WorkerRepository.instance;
    final sent = await repo.resendOtp(widget.phone);

    if (!mounted) return;

    setState(() => _isResending = false);
    // Only a code the server sent is reported as sent (TG-29)
    if (sent) _startResendTimer();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: Key(sent ? 'otp_resent' : 'otp_resend_failed'),
        content: Text(sent
            ? tr('worker.otp.otp_sent_again_to')
            : repo.lastLoginError?.outcomeUnknown == true
                ? tr('err_result_unknown')
                : otpFailureMessage(repo.lastLoginErrorCode, repo.lastLoginError?.statusCode, fallback: 'worker.otp.resend_failed')),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formattedPhone = WorkerValidators.formatMobile(widget.phone);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.otp.verify_otp')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.sms_outlined,
                      size: 56,
                      color: FixKaroTheme.softFawn,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('worker.otp.enter_otp'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr('worker.otp.we_sent_a_6', {'formattedPhone': formattedPhone}),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: FixKaroTheme.mutedText,
                          ),
                    ),
                    const SizedBox(height: 32),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                          borderRadius:
                              BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: FixKaroDesignSystem.errorRose),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    FixKaroInputField(
                      controller: _otpController,
                      label: tr('worker.otp.6_digit_otp'),
                      hintText: tr('worker.otp.enter_otp'),
                      prefixIcon: Icons.pin_outlined,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: WorkerValidators.validateOtp,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('worker.otp.didn_t_receive_otp'),
                          style: TextStyle(
                            color: FixKaroTheme.mutedText,
                            fontSize: 13,
                          ),
                        ),
                        TextButton(
                          onPressed:
                              _resendSeconds > 0 || _isResending ? null : _handleResend,
                          child: _isResending
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  _resendSeconds > 0
                                      ? tr('worker.otp.resend_in_resendseconds_s', {'resendSeconds': _resendSeconds})
                                      : tr('worker.otp.resend_otp'),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleVerify,
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(tr('worker.otp.verify_continue')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
