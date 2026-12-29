import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'dart:async';
import '../../../core/network/user_message.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/network/auth_repository.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile_model.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../../../core/services/localization_service.dart';
import '../../auth/truecaller/truecaller_login_section.dart';
import '../../auth/truecaller/truecaller_wiring.dart';
import '../../../core/widgets/legal_consent.dart';
import 'legal_pages.dart';

/// Dedicated full-screen authentication screen for Customer OTP login.
class CustomerLoginScreen extends StatefulWidget {
  const CustomerLoginScreen({super.key});

  static const String routeName = '/customer-login';

  @override
  State<CustomerLoginScreen> createState() => _CustomerLoginScreenState();
}

class _CustomerLoginScreenState extends State<CustomerLoginScreen> {
  static DateTime? _cooldownUntil;

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  bool _otpSent = false;
  bool _isSubmitting = false;
  // PV-08: "I am 18 or older" before sign-up (remembered once given)
  bool _age = AgeDeclaration.declared;
  String? _errorMessage;
  int _resendCooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkExistingCooldown();
  }

  void _checkExistingCooldown() {
    if (_cooldownUntil != null && _cooldownUntil!.isAfter(DateTime.now())) {
      final remaining = _cooldownUntil!.difference(DateTime.now()).inSeconds;
      if (remaining > 0) {
        _resendCooldown = remaining;
        _startTimer();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final rem = _cooldownUntil != null
          ? _cooldownUntil!.difference(DateTime.now()).inSeconds
          : 0;
      if (rem <= 0) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown = rem);
      }
    });
  }

  void _startCooldown() {
    _cooldownUntil = DateTime.now().add(const Duration(seconds: 30));
    setState(() => _resendCooldown = 30);
    _startTimer();
  }

  Future<void> _handleRequestOtp() async {
    final phone = _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');
    if (phone.length != 10) {
      setState(() => _errorMessage = tr('customer_login.phone_invalid'));
      return;
    }

    if (_cooldownUntil != null && _cooldownUntil!.isAfter(DateTime.now())) {
      final rem = _cooldownUntil!.difference(DateTime.now()).inSeconds;
      setState(() => _errorMessage = tr('customer_login.wait_otp', {'seconds': rem}));
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await AuthRepository.instance.requestOtp(phone, consentTimestamp: DateTime.now().toUtc().toIso8601String());
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _isSubmitting = false;
      });
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('customer_login.otp_sent_successfully_to_your'))),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = userMessage(e, fallbackKey: 'customer_login.failed_to_send_otp_please');
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final phone = _phoneController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      setState(() => _errorMessage = tr('customer_login.otp_incomplete'));
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await AuthRepository.instance.verifyOtp(phone, otp);
      await ProfileRepository.instance.onLoginSuccess(phone);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = userMessage(e, fallbackKey: 'customer_login.invalid_otp_please_check_the');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FixKaroDesignSystem.cardSurface,
      appBar: AppBar(
        title: Text(
          _otpSent ? tr('customer_login.enter_code') : tr('customer_login.customer_login'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 20),
                  child: FixKaroLogo.primary(height: 84),
                ),
              ),
              Text(
                _otpSent
                    ? tr('customer_login.otp_sent_to', {'phone': _phoneController.text.trim()})
                    : tr('customer_login.enter_phone'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FixKaroTheme.mutedText),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _phoneController,
                maxLength: 10,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: InputDecoration(
                  labelText: tr('customer_login.mobile_number'),
                  hintText: '98765 43210',
                  prefixText: '+91 ',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  suffixIcon: _otpSent
                      ? TextButton(
                          onPressed: (_isSubmitting || _resendCooldown > 0) ? null : _handleRequestOtp,
                          child: Text(
                            _resendCooldown > 0 ? tr('customer_login.resend_in', {'seconds': _resendCooldown}) : tr('customer_login.resend'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        )
                      : null,
                ),
                keyboardType: TextInputType.phone,
                enabled: !_otpSent && !_isSubmitting,
              ),
              if (_otpSent) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _otpController,
                  decoration: InputDecoration(
                    labelText: tr('customer_login.6_digit_otp'),
                    hintText: '123456',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  enabled: !_isSubmitting,
                  autofocus: true,
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13),
                ),
              ],
              if (!_otpSent) ...[
                const SizedBox(height: 12),
                AgeDeclarationTile(value: _age, onChanged: (v) => setState(() => _age = v)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const Key('customer_login_submit'),
                  onPressed: (_isSubmitting || (!_otpSent && !_age)) ? null : (_otpSent ? _handleVerifyOtp : _handleRequestOtp),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_otpSent ? tr('customer_login.verify_login') : tr('customer_login.send_otp')),
                ),
              ),
              if (!_otpSent) ...[
                // 1-tap sign-up also needs the 18+ declaration
                AbsorbPointer(
                  absorbing: !_age,
                  child: Opacity(
                    opacity: _age ? 1 : 0.4,
                    child: TruecallerLoginSection(
                      showConsent: true,
                      flow: customerTruecallerFlow(),
                      onSignedIn: () {
                        if (mounted) Navigator.of(context).pop(true);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
                    children: [
                      TextSpan(text: tr('customer_login.by_requesting_otp_you_agree')),
                      TextSpan(
                        text: tr('customer_login.terms_of_service'),
                        style: const TextStyle(decoration: TextDecoration.underline),
                        recognizer: TapGestureRecognizer()
                          // PV-10: the in-app text (the website has no terms page yet)
                          ..onTap = () => showTerms(context),
                      ),
                      TextSpan(text: tr('customer_login.and')),
                      TextSpan(
                        text: tr('customer_login.privacy_policy'),
                        style: const TextStyle(decoration: TextDecoration.underline),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () => showPrivacyPolicy(context),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 16),
              const Center(child: HelpContacts()),
              // ─── DEV-ONLY: Instant login bypass for local inspection ───────
              // This block is stripped from release builds (kDebugMode = false).
              // Remove this entire block before shipping to production.
              if (kDebugMode) ...[
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: Text(
                    tr('customer_login.dev_mode_remove_before_release'),
                    style: TextStyle(
                      color: Colors.orange,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange,
                      side: const BorderSide(color: Colors.orange),
                    ),
                    onPressed: _handleDevLogin,
                    icon: const Icon(Icons.developer_mode_rounded, size: 16),
                    label: Text(tr('customer_login.dev_login_debug_only')),
                  ),
                ),
              ],
              // ─────────────────────────────────────────────────────────────
            ],
          ),
        ),
      ),
    );
  }

  /// DEV-ONLY: Instantly authenticates a fake local customer identity.
  /// Guarded by [kDebugMode] — this code path is dead in release builds.
  /// To remove: delete this method and the `if (kDebugMode)` block above.
  void _handleDevLogin() {
    assert(() {
      ProfileRepository.instance.login(
        profile: UserProfile(
          id: 'dev-customer-local',
          name: '[DEV] Test Customer',
          email: 'dev@fixkaro.local',
          phone: '+910000000000',
          memberSince: DateTime(2025, 1, 1),
        ),
      );
      // Mark auth token as present so isAuthenticated checks pass.
      AuthRepository.instance.currentUserNotifier.value = const AuthUser(
        id: 'dev-customer-local',
        phone: '+910000000000',
        role: 'CUSTOMER',
      );
      return true;
    }());
    if (context.mounted) Navigator.of(context).pop(true);
  }
}
