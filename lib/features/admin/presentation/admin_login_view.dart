import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../data/admin_repository.dart';

class AdminLoginView extends StatefulWidget {
  const AdminLoginView({super.key});

  @override
  State<AdminLoginView> createState() => _AdminLoginViewState();
}

class _AdminLoginViewState extends State<AdminLoginView> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final AdminRepository _repository = AdminRepository.instance;

  bool _otpSent = false;
  bool _isLoading = false;
  String? _errorMessage;
  int _countdown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _countdown = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        setState(() => _countdown = 0);
      }
    });
  }

  String _formatPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
    return raw.trim();
  }

  Future<void> _handleRequestOtp() async {
    final raw = _phoneController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMessage = 'Please enter your registered mobile number.');
      return;
    }
    final formatted = _formatPhone(raw);
    if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(formatted)) {
      setState(() => _errorMessage = 'Please enter a valid 10-digit Indian mobile number.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final success = await _repository.requestOtp(formatted);
    if (!mounted) return;

    if (success) {
      setState(() {
        _otpSent = true;
        _isLoading = false;
      });
      _startCountdown();
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to send OTP. Please check your mobile number or try again.';
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final otp = _otpController.text.trim();
    if (otp.length != 6) {
      setState(() => _errorMessage = 'Please enter the 6-digit OTP sent to your phone.');
      return;
    }

    final formatted = _formatPhone(_phoneController.text.trim());

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final success = await _repository.verifyOtp(phone: formatted, otp: otp);
    if (!mounted) return;

    setState(() => _isLoading = false);

    if (!success) {
      setState(() {
        _errorMessage = 'Invalid or expired OTP, or unauthorized admin account.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AdminEditorialTheme.darkTheme,
      child: Scaffold(
        backgroundColor: const Color(0xFF08080A),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              width: 440,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1117),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF30363D)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandGold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          color: FixKaroDesignSystem.brandGold,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'FixKaro Operations',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.2,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Admin & Operations Console',
                              style: TextStyle(
                                color: Color(0xFF8B949E),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Error alert
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Phone Input
                  const Text(
                    'Mobile Phone Number',
                    style: TextStyle(color: Color(0xFFC9D1D9), fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('admin_phone_field'),
                    controller: _phoneController,
                    enabled: !_isLoading && !_otpSent,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'e.g. 9109048346 or +919109048346',
                      hintStyle: const TextStyle(color: Color(0xFF484F58), fontSize: 14),
                      prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF8B949E), size: 18),
                      filled: true,
                      fillColor: const Color(0xFF161B22),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF30363D)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF30363D)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: FixKaroDesignSystem.brandGold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // OTP Input (if sent)
                  if (_otpSent) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Verification Code (OTP)',
                          style: TextStyle(color: Color(0xFFC9D1D9), fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        if (_countdown > 0)
                          Text(
                            'Resend in ${_countdown}s',
                            style: const TextStyle(color: Color(0xFF8B949E), fontSize: 12),
                          )
                        else
                          TextButton(
                            onPressed: _isLoading ? null : _handleRequestOtp,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Resend OTP',
                              style: TextStyle(color: FixKaroDesignSystem.brandGold, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('admin_otp_field'),
                      controller: _otpController,
                      enabled: !_isLoading,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(color: Colors.white, fontSize: 16, letterSpacing: 6),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '000000',
                        hintStyle: const TextStyle(color: Color(0xFF484F58), letterSpacing: 4),
                        prefixIcon: const Icon(Icons.lock_clock_outlined, color: Color(0xFF8B949E), size: 18),
                        filled: true,
                        fillColor: const Color(0xFF161B22),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFF30363D)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFF30363D)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: FixKaroDesignSystem.brandGold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Action Button
                  SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      key: Key(_otpSent ? 'admin_verify_otp_btn' : 'admin_request_otp_btn'),
                      onPressed: _isLoading ? null : (_otpSent ? _handleVerifyOtp : _handleRequestOtp),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandGold,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                            )
                          : Text(
                              _otpSent ? 'Verify & Sign In' : 'Send One-Time Password',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                    ),
                  ),

                  // Reset phone option if OTP sent
                  if (_otpSent) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                setState(() {
                                  _otpSent = false;
                                  _otpController.clear();
                                  _errorMessage = null;
                                });
                              },
                        child: const Text(
                          'Change phone number',
                          style: TextStyle(color: Color(0xFF8B949E), fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
