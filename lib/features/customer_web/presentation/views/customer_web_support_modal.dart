import 'package:flutter/material.dart';
import '../../../../core/config/support_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../data/support_repository.dart';
import '../widgets/dimensional_3d_card.dart';

class CustomerWebSupportModal extends StatefulWidget {
  const CustomerWebSupportModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
          child: const CustomerWebSupportModal(),
        ),
      ),
    );
  }

  @override
  State<CustomerWebSupportModal> createState() => _CustomerWebSupportModalState();
}

class _CustomerWebSupportModalState extends State<CustomerWebSupportModal>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _subjectController = TextEditingController();
  final _descController = TextEditingController();
  String _selectedCategory = 'Booking & Scheduling';
  String? _selectedBookingId;
  bool _isSubmitting = false;

  final List<String> _categories = [
    'Booking & Scheduling',
    'Technician Delay / No Show',
    'Payment, Refunds & Invoices',
    '30-Day Warranty & Rework Claim',
    'Other Service Issue',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    CustomerSupportRepository.instance.fetchMyTickets();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _subjectController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submitTicket() async {
    final subject = _subjectController.text.trim();
    final desc = _descController.text.trim();

    if (subject.isEmpty || desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a ticket subject and description.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await CustomerSupportRepository.instance.createTicket(
        category: _selectedCategory,
        subject: subject,
        description: desc,
        bookingId: _selectedBookingId,
      );

      if (!mounted) return;

      setState(() {
        _isSubmitting = false;
        _subjectController.clear();
        _descController.clear();
        _selectedBookingId = null;
      });

      _tabController.animateTo(2); // Switch to My Tickets

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Support ticket submitted successfully! Check My Tickets tab.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : 'Your ticket was not sent. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dimensional3DCard(
      elevation: 4,
      backgroundColor: Colors.white,
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.heroSurface,
                  borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: const Icon(Icons.headset_mic_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Help & Customer Support',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.brandNavy,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: FixKaroDesignSystem.mutedBrown, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.heroSurface,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: FixKaroDesignSystem.brandNavy,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm - 2),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
              ),
              labelColor: Colors.white,
              unselectedLabelColor: FixKaroDesignSystem.mutedBrown,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              tabs: const [
                Tab(text: 'Help FAQs'),
                Tab(text: 'Raise Ticket'),
                Tab(text: 'My Tickets'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildFaqTab(),
                _buildRaiseTicketTab(),
                _buildMyTicketsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaqTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select an issue topic below for instant resolution guidance or connect with our support desk.',
            style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 10),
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
          const SizedBox(height: 10),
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
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.heroSurface,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                  ),
                  child: const Icon(Icons.phone_in_talk_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Talk to us',
                        style: TextStyle(
                          color: FixKaroDesignSystem.brandNavy,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [SupportConfig.supportPhone, SupportConfig.supportEmail].where((c) => c.isNotEmpty).join(' • '),
                        style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRaiseTicketTab() {
    final bookings = BookingRepository.instance.bookingsNotifier.value;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Issue Category', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedCategory,
                isExpanded: true,
                style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
                items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCategory = v);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (bookings.isNotEmpty) ...[
            const Text('Link Booking (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedBookingId,
                  isExpanded: true,
                  hint: const Text('Select a recent booking', style: TextStyle(fontSize: 13, color: FixKaroDesignSystem.mutedBrown)),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('None / General Inquiry')),
                    ...bookings.take(8).map((b) => DropdownMenuItem<String?>(
                          value: b.id,
                          child: Text('${b.service.name} (#${b.id})', style: const TextStyle(fontSize: 13)),
                        )),
                  ],
                  onChanged: (v) => setState(() => _selectedBookingId = v),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          const Text('Subject', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
          const SizedBox(height: 6),
          TextField(
            controller: _subjectController,
            style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
            decoration: _inputDecoration('Brief summary of the issue'),
          ),
          const SizedBox(height: 12),
          const Text('Detailed Description', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
          const SizedBox(height: 6),
          TextField(
            controller: _descController,
            maxLines: 4,
            style: const TextStyle(fontSize: 13, color: FixKaroDesignSystem.brandNavy),
            decoration: _inputDecoration('Describe what happened and how we can assist...'),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submitTicket,
              icon: _isSubmitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded, size: 16),
              label: Text(_isSubmitting ? 'Submitting Ticket...' : 'Submit Support Ticket'),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.brandOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                elevation: 2,
                shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyTicketsTab() {
    return ValueListenableBuilder<List<CustomerSupportTicket>>(
      valueListenable: CustomerSupportRepository.instance.ticketsNotifier,
      builder: (ctx, tickets, _) {
        if (tickets.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inbox_outlined, size: 48, color: FixKaroDesignSystem.mutedBrown.withValues(alpha: 0.4)),
                const SizedBox(height: 12),
                const Text('No support tickets filed yet', style: TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                const SizedBox(height: 4),
                const Text('Use the "Raise Ticket" tab if you need assistance with an order.', style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.mutedBrown)),
              ],
            ),
          );
        }

        return ListView.builder(
          itemCount: tickets.length,
          itemBuilder: (ctx, index) {
            final t = tickets[index];
            final isResolved = t.status == 'RESOLVED';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(t.id, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: FixKaroDesignSystem.brandNavy)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isResolved
                              ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                              : FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          t.status,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isResolved ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(t.subject, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 2),
                  Text(t.category, style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.mutedBrown)),
                  const SizedBox(height: 8),
                  Text(t.description, style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandNavy, height: 1.3)),
                  if (t.resolutionNote != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.heroSurface,
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.check_circle_outline_rounded, size: 14, color: FixKaroDesignSystem.successGreen),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Resolution: ${t.resolutionNote!}',
                              style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: FixKaroDesignSystem.mutedBrown.withValues(alpha: 0.7), fontSize: 12),
      filled: true,
      fillColor: FixKaroDesignSystem.heroSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
        borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
              side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
            ),
            title: Text(title, style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: faqs.map((faq) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.arrow_right_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(faq, style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, height: 1.3)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          border: Border.all(color: FixKaroDesignSystem.cardBorder),
          boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
              ),
              child: Icon(icon, color: FixKaroDesignSystem.brandNavy, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: FixKaroDesignSystem.brandNavy,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: FixKaroDesignSystem.mutedBrown, size: 18),
          ],
        ),
      ),
    );
  }
}
