import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/profile/data/profile_repository.dart';

class CustomerWebReferralModal extends StatelessWidget {
  const CustomerWebReferralModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
          child: const CustomerWebReferralModal(),
        ),
      ),
    );
  }

  String _getReferralCode() {
    final user = ProfileRepository.instance.currentProfile;
    if (user.id.isNotEmpty) {
      final sanitized = user.id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
      return 'FK${sanitized.padRight(6, 'X').substring(0, 6)}';
    }
    return 'FIXKARO2026';
  }

  @override
  Widget build(BuildContext context) {
    final code = _getReferralCode();

    return Padding(
      padding: const EdgeInsets.all(28),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.card_giftcard_rounded, color: FixKaroDesignSystem.brandNavy, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Refer & Earn Rewards',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: FixKaroDesignSystem.brandNavy,
                          ),
                        ),
                        Text(
                          'Give ₹50, Get ₹100 for every friend',
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Hero Reward Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [FixKaroDesignSystem.brandNavy, Color(0xFF1A3A5C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 3),
              ),
              child: Column(
                children: [
                  const Text(
                    'YOUR UNIQUE REFERRAL CODE',
                    style: TextStyle(color: FixKaroDesignSystem.brandOrange, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          code,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                          tooltip: 'Copy Code',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: code));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Referral code $code copied!'), duration: const Duration(seconds: 2)),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Your friends get ₹50 off their first booking, and you receive ₹100 FixKaro Wallet credit when their service is completed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // How It Works
            const Text('How It Works', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
            const SizedBox(height: 12),
            _stepItem(1, 'Share your code', 'Send your unique code to friends and neighbors.'),
            _stepItem(2, 'Friend books a visit', 'They get ₹50 discount automatically on checkout.'),
            _stepItem(3, 'You earn ₹100', 'Instant wallet credit added upon service completion.'),
            const SizedBox(height: 20),

            // Referral Stats
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text('0', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy)),
                      SizedBox(height: 2),
                      Text('Friends Joined', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                    ],
                  ),
                  VerticalDivider(color: FixKaroDesignSystem.cardBorder, width: 24),
                  Column(
                    children: [
                      Text('₹0', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.successGreen)),
                      SizedBox(height: 2),
                      Text('Earned to Wallet', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Share Button
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () {
                  final text = 'Fix home repairs effortlessly with FixKaro! Use my referral code $code for flat ₹50 off your first service: https://fixkaro.in';
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invitation link copied to clipboard! Share it with your friends.')),
                  );
                },
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Share Invite Link', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.brandOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                  shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepItem(int step, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: FixKaroDesignSystem.brandNavy,
            child: Text('$step', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
