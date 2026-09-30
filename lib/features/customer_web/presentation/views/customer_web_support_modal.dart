import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';

class CustomerWebSupportModal extends StatelessWidget {
  const CustomerWebSupportModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: FixKaroDesignSystem.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
          child: const CustomerWebSupportModal(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                const Row(
                  children: [
                    Icon(Icons.headset_mic_rounded, color: FixKaroTheme.softFawn, size: 24),
                    SizedBox(width: 10),
                    Text(
                      'Help & Customer Support',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: FixKaroTheme.carbonBlack,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Select an issue topic below for immediate resolution guidance or contact our customer desk.',
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 20),

            _buildSupportTile(
              context,
              icon: Icons.calendar_today_rounded,
              title: 'Booking & Slot Issues',
              subtitle: 'Rescheduling, technician delay, slot changes, or cancellation queries',
              faqs: [
                'How to reschedule a booking before technician arrival',
                'What to do if technician is running late beyond slot',
                'Changing service address after booking creation',
                'Cancellation policy & instant refund credit timelines',
              ],
            ),
            const SizedBox(height: 12),

            _buildSupportTile(
              context,
              icon: Icons.payment_rounded,
              title: 'Payments & Refunds',
              subtitle: 'Double debit, UPI pending status, invoice receipts, or refund tracking',
              faqs: [
                'Money debited but booking status shows unpaid',
                'How to download official GST service invoice',
                'Refund timeframe for cancelled bookings (24-48 hrs)',
                'Accepted payment modes: UPI, Cards, NetBanking, COD',
              ],
            ),
            const SizedBox(height: 12),

            _buildSupportTile(
              context,
              icon: Icons.verified_user_rounded,
              title: 'Quality & 30-Day Warranty',
              subtitle: 'Service rework request, part replacement, or post-repair issues',
              faqs: [
                'FixKaro 30-Day Rework Guarantee details',
                'How to claim free rework if repair issue recurs',
                'Spare parts warranty & pricing transparency',
              ],
            ),
            const SizedBox(height: 24),

            // Immediate Helpline Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.heroSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.phone_in_talk_rounded, color: FixKaroTheme.carbonBlack, size: 22),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '24×7 Toll-Free Support Line',
                          style: TextStyle(
                            color: FixKaroTheme.carbonBlack,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '1800-267-3490 • support@fixkaro.in',
                          style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSupportTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required List<String> faqs,
  }) {
    return InkWell(
      onTap: () {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: FixKaroDesignSystem.cardSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            ),
            title: Text(title, style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: faqs.map((faq) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.arrow_right_rounded, color: FixKaroTheme.softFawn, size: 20),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(faq, style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, height: 1.3)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close', style: TextStyle(color: FixKaroTheme.softFawn, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: FixKaroDesignSystem.cardSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: FixKaroDesignSystem.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: FixKaroTheme.carbonBlack, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: FixKaroTheme.carbonBlack,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: FixKaroTheme.mutedText, size: 20),
          ],
        ),
      ),
    );
  }
}
