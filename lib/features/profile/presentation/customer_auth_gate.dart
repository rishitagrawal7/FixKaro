import 'dart:async';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/network/auth_repository.dart';
import '../data/profile_repository.dart';

import 'customer_login_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/network/user_message.dart';
import '../../../core/widgets/legal_consent.dart';

// ═══════════════════════════════════════════════════════════════════════════
// DEV BYPASS — Only active in debug builds.
// In release / production builds, this evaluates to false and real login is enforced.
// ═══════════════════════════════════════════════════════════════════════════
const bool _kDevBypassAuthFlag = bool.fromEnvironment('DEV_BYPASS_AUTH', defaultValue: false);
bool get kDevBypassAuth => !kReleaseMode && kDebugMode && _kDevBypassAuthFlag;



/// Checks if the customer is authenticated.
/// If not, launches the dedicated login screen and waits for successful authentication.
/// Returns true if authenticated, false if dismissed/cancelled.
Future<bool> ensureCustomerAuthenticated(BuildContext context) async {
  if (ProfileRepository.instance.isLoggedInNotifier.value &&
      AuthRepository.instance.currentUserNotifier.value != null) {
    return true;
  }

  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      settings: const RouteSettings(name: CustomerLoginScreen.routeName),
      builder: (_) => const CustomerLoginScreen(),
    ),
  );

  return result ?? false;
}


class CustomerAuthSheet extends StatefulWidget {
  const CustomerAuthSheet({super.key});

  @override
  State<CustomerAuthSheet> createState() => _CustomerAuthSheetState();
}

class _CustomerAuthSheetState extends State<CustomerAuthSheet> {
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
      final rem = _cooldownUntil != null ? _cooldownUntil!.difference(DateTime.now()).inSeconds : 0;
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
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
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
      await AuthRepository.instance.requestOtp(phone);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _isSubmitting = false;
      });
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('customer_auth_gate.otp_sent_successfully_to_your'))),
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        FixKaroDesignSystem.spacingLg,
        FixKaroDesignSystem.spacingLg,
        FixKaroDesignSystem.spacingLg,
        FixKaroDesignSystem.spacingLg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _otpSent ? tr('customer_login.enter_code') : tr('customer_login.login_to_continue'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _otpSent
                  ? tr('customer_login.otp_sent_to', {'phone': _phoneController.text.trim()})
                  : tr('customer_login.enter_phone'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FixKaroTheme.mutedText),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _phoneController,
              decoration: InputDecoration(
                labelText: tr('customer_auth_gate.mobile_number'),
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
                  labelText: tr('customer_auth_gate.6_digit_otp'),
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
              const LegalLinks(),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('auth_gate_submit'),
                onPressed: (_isSubmitting || (!_otpSent && !_age)) ? null : (_otpSent ? _handleVerifyOtp : _handleRequestOtp),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_otpSent ? tr('customer_login.verify_continue') : tr('customer_login.send_otp')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
