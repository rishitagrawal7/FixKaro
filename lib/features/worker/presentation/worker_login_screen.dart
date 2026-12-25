import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/legal_consent.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../data/worker_repository.dart';
import '../domain/worker_validators.dart';
import 'worker_otp_screen.dart';
import 'worker_main_navigation.dart';
import 'worker_registration_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../auth/truecaller/truecaller_login_section.dart';
import '../../auth/truecaller/truecaller_wiring.dart';

class WorkerLoginScreen extends StatefulWidget {
  const WorkerLoginScreen({super.key, this.repository});

  /// Tests pass a repository with a fake server; the app uses the shared one.
  final WorkerRepository? repository;

  @override
  State<WorkerLoginScreen> createState() => _WorkerLoginScreenState();
}

class _WorkerLoginScreenState extends State<WorkerLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final phone = _phoneController.text.trim();
      final repo = widget.repository ?? WorkerRepository.instance;
      final success = await repo.requestOtp(phone);

      if (!mounted) return;

      if (success) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WorkerOtpScreen(phone: phone),
          ),
        );
      } else {
        setState(() {
          _errorMessage = repo.lastLoginError?.outcomeUnknown == true
              ? tr('err_result_unknown')
              : otpFailureMessage(repo.lastLoginErrorCode, repo.lastLoginError?.statusCode, fallback: 'worker.login.could_not_send_otp');
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = tr('worker.registration.something_went_wrong_please');
          _isLoading = false;
        });
      }
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                    const SizedBox(height: 24),
                    const Center(
                      child: FixKaroLogo.primary(height: 90),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('worker.login.partner_portal'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr('worker.login.sign_in_with_your'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: FixKaroTheme.mutedText,
                          ),
                    ),
                    const SizedBox(height: 36),
                    if (_errorMessage != null) ...[
                      _buildErrorBanner(_errorMessage!),
                      const SizedBox(height: 16),
                    ],
                    FixKaroInputField(
                      controller: _phoneController,
                      label: tr('worker.common.mobile_number'),
                      hintText: tr('worker.login.10_digit_mobile_number'),
                      prefixText: '+91 ',
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: WorkerValidators.validateMobile,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleContinue,
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(tr('worker.login.get_otp')),
                      ),
                    ),
                    TruecallerLoginSection(
                      flow: workerTruecallerFlow(),
                      onSignedIn: () {
                        if (!mounted) return;
                        // The same next step as after the OTP: the app, or registration for a new professional
                        final repo = WorkerRepository.instance;
                        if (repo.isRegistered) {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const WorkerMainNavigation()),
                            (_) => false,
                          );
                        } else {
                          final digits = repo.profileNotifier.value.phone.replaceAll(RegExp(r'\D'), '');
                          final phone = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => WorkerRegistrationScreen(phone: phone)),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      tr('worker.login.by_continuing_you_agree'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: FixKaroTheme.mutedText,
                          ),
                    ),
                    // PV-03: the privacy policy and terms, readable before signing in
                    const LegalLinks(),
                    if (kDebugMode) ...[
                      const SizedBox(height: 8),
                      Text(
                        tr('worker.login.dev_otp_123456'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: FixKaroTheme.mutedText,
                              fontStyle: FontStyle.italic,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(
          color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: FixKaroDesignSystem.errorRose,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: FixKaroDesignSystem.errorRose,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
