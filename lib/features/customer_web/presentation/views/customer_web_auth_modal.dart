import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebAuthModal extends StatefulWidget {
  final VoidCallback? onLoginSuccess;

  const CustomerWebAuthModal({super.key, this.onLoginSuccess});

  static Future<bool?> show(BuildContext context) {
    if (CustomerWebResponsiveContainer.isMobile(context)) {
      return showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: FixKaroDesignSystem.cardSurface,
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
          backgroundColor: FixKaroDesignSystem.cardSurface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20)),
            side: BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          child: const SizedBox(
            width: 440,
            child: CustomerWebAuthModal(),
          ),
        ),
      );
    }
  }

  @override
  State<CustomerWebAuthModal> createState() => _CustomerWebAuthModalState();
}

class _CustomerWebAuthModalState extends State<CustomerWebAuthModal> {
  final _phoneController = TextEditingController(text: '+91 98250 84623');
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
      setState(() => _errorMessage = 'Please enter your mobile number.');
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
        _infoMessage = '6-digit OTP dispatched to $phone.';
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      setState(() {
        _isLoading = false;
        _errorMessage = msg.contains('rate') || msg.contains('many')
            ? 'Too many attempts. Please wait a minute and retry.'
            : 'Unable to send OTP. Please check your connection and retry.';
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final phone = _phoneController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      setState(() => _errorMessage = 'Please enter a valid 6-digit OTP code.');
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
      final msg = e.toString().toLowerCase();
      setState(() {
        _isLoading = false;
        _errorMessage = msg.contains('timeout') || msg.contains('socket') || msg.contains('connection')
            ? 'Network timeout during verification. Please retry.'
            : 'Invalid or expired OTP code. Please check and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: FixKaroTheme.carbonBlack,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer Login',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Secure OTP authentication',
                      style: TextStyle(
                        fontSize: 12,
                        color: FixKaroTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
                splashRadius: 20,
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Mobile Phone Number',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: FixKaroTheme.carbonBlack,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            enabled: !_isLoading,
            style: const TextStyle(color: FixKaroTheme.carbonBlack),
            decoration: InputDecoration(
              hintText: '+91 98250 84623',
              hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6)),
              prefixIcon: const Icon(Icons.phone_iphone, color: FixKaroTheme.softFawn),
              filled: true,
              fillColor: FixKaroDesignSystem.ivoryMist,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 2),
              ),
              suffixIcon: !_otpSent
                  ? TextButton(
                      onPressed: _isLoading ? null : _handleSendOtp,
                      child: const Text(
                        'Send OTP',
                        style: TextStyle(color: FixKaroTheme.softFawn, fontWeight: FontWeight.bold),
                      ),
                    )
                  : null,
            ),
          ),
          if (_otpSent) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '6-Digit OTP Code',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: FixKaroTheme.carbonBlack,
                  ),
                ),
                TextButton(
                  onPressed: _isLoading ? null : _handleSendOtp,
                  child: const Text(
                    'Resend OTP',
                    style: TextStyle(color: FixKaroTheme.softFawn, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _otpController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              enabled: !_isLoading,
              style: const TextStyle(
                color: FixKaroTheme.carbonBlack,
                fontSize: 18,
                letterSpacing: 8,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.5), letterSpacing: 4),
                prefixIcon: const Icon(Icons.lock_outline_rounded, color: FixKaroTheme.softFawn),
                filled: true,
                fillColor: FixKaroDesignSystem.ivoryMist,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 2),
                ),
              ),
            ),
          ],
          if (_infoMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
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
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : (_otpSent ? _handleVerifyOtp : _handleSendOtp),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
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
                      _otpSent ? 'Verify & Log In' : 'Continue with Phone',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'By continuing, you agree to FixKaro\'s Terms of Service and Privacy Policy.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: FixKaroTheme.mutedText.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
