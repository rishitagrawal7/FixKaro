import '../../../profile/presentation/legal_pages.dart';
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/network/user_message.dart';
import '../../../auth/qr/web_qr_login_panel.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebAuthModal extends StatefulWidget {
  final VoidCallback? onLoginSuccess;

  const CustomerWebAuthModal({super.key, this.onLoginSuccess});

  static Future<bool?> show(BuildContext context) {
    if (CustomerWebResponsiveContainer.isMobile(context)) {
      return showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: const CustomerWebAuthModal(),
        ),
      );
    } else {
      return showDialog<bool>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: const CustomerWebAuthModal(),
          ),
        ),
      );
    }
  }

  @override
  State<CustomerWebAuthModal> createState() => _CustomerWebAuthModalState();
}

class _CustomerWebAuthModalState extends State<CustomerWebAuthModal> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();

  bool _otpSent = false;
  bool _isLoading = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleSendOtp() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _errorMessage = tr('web.auth.please_enter_your_mobile_number'));
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await AuthRepository.instance.requestOtp(phone);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _isLoading = false;
        _infoMessage = tr('web.auth.6_digit_otp_dispatched_to', {'phone': phone});
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = userMessage(e, fallbackKey: 'web.auth.unable_to_send_otp_please');
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final phone = _phoneController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      setState(() => _errorMessage = tr('web.auth.please_enter_a_valid_6'));
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthRepository.instance.verifyOtp(phone, otp);
      if (!mounted) return;
      widget.onLoginSuccess?.call();
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = userMessage(e, fallbackKey: 'web.auth.invalid_or_expired_otp_code');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);

    return Dimensional3DCard(
      elevation: 4,
      backgroundColor: Colors.white,
      borderRadius: BorderRadius.circular(
        isMobile ? FixKaroDesignSystem.radiusLg : FixKaroDesignSystem.radiusXl,
      ),
      padding: EdgeInsets.all(isMobile ? 18 : 28),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.heroSurface,
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: FixKaroDesignSystem.brandNavy,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('web.auth.customer_login'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        tr('web.auth.secure_otp_authentication'),
                        style: TextStyle(
                          fontSize: 11,
                          color: FixKaroDesignSystem.mutedBrown,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).pop(false),
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(Icons.close, size: 18, color: FixKaroDesignSystem.mutedBrown),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // ── Mobile Phone Number Field ────────────────────────
            Text(
              tr('web.auth.mobile_phone_number'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: FixKaroDesignSystem.brandNavy,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
              ),
              child: TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                enabled: !_isLoading,
                style: const TextStyle(
                  color: FixKaroDesignSystem.brandNavy,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: '+91 98765 43210',
                  hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6), fontSize: 13),
                  prefixIcon: const Icon(Icons.phone_iphone_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                  filled: true,
                  fillColor: FixKaroDesignSystem.heroSurface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: InputBorder.none,
                  suffixIcon: !_otpSent
                      ? Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: TextButton(
                            onPressed: _isLoading ? null : _handleSendOtp,
                            child: Text(
                              tr('web.auth.send_otp'),
                              style: TextStyle(
                                color: FixKaroDesignSystem.brandOrange,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),

            // ── OTP Field (When Sent) ────────────────────────────
            if (_otpSent) ...[
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('web.auth.6_digit_otp_code'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                  TextButton(
                    onPressed: _isLoading ? null : _handleSendOtp,
                    child: Text(
                      tr('web.auth.resend_otp'),
                      style: TextStyle(color: FixKaroDesignSystem.brandOrange, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                ),
                child: TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  enabled: !_isLoading,
                  style: const TextStyle(
                    color: FixKaroDesignSystem.brandNavy,
                    fontSize: 18,
                    letterSpacing: 8,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••••',
                    hintStyle: TextStyle(
                      color: FixKaroTheme.mutedText.withValues(alpha: 0.5),
                      letterSpacing: 6,
                    ),
                    prefixIcon: const Icon(Icons.lock_outline_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                    filled: true,
                    fillColor: FixKaroDesignSystem.heroSurface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],

            // ── Info Message ─────────────────────────────────────
            if (_infoMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_outline, color: FixKaroDesignSystem.successGreen, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _infoMessage!,
                        style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ── Error Message ────────────────────────────────────
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _errorMessage = null),
                      child: const Icon(Icons.close_rounded, color: FixKaroDesignSystem.errorRose, size: 16),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),

            // ── Submit Button ────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isLoading
                    ? null
                    : (_otpSent ? _handleVerifyOtp : _handleSendOtp),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.brandNavy,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  ),
                  elevation: 2,
                  shadowColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.3),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _otpSent ? tr('web.auth.verify_log_in') : tr('web.auth.continue_with_phone'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),

            // Sign in by scanning a QR with the app (shown only while the server flag is on)
            WebQrLoginPanel(onSignedIn: () {
              if (!mounted) return;
              widget.onLoginSuccess?.call();
              Navigator.of(context).pop(true);
            }),
            const SizedBox(height: 14),

            // ── Terms Footer ─────────────────────────────────────
            Center(
              child: Text(
                tr('web.auth.by_continuing_you_agree_to'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: FixKaroTheme.mutedText.withValues(alpha: 0.7),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  key: const Key('web_terms_link'),
                  onPressed: () => showTerms(context),
                  child: Text(tr('customer_login.terms_of_service')),
                ),
                TextButton(
                  key: const Key('web_privacy_link'),
                  onPressed: () => showPrivacyPolicy(context),
                  child: Text(tr('customer_login.privacy_policy')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
