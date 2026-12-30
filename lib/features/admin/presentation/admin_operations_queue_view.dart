import 'package:flutter/material.dart';
import '../../../core/utils/money_text.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminOperationsQueueView extends StatefulWidget {
  const AdminOperationsQueueView({super.key});

  @override
  State<AdminOperationsQueueView> createState() => _AdminOperationsQueueViewState();
}

class _AdminOperationsQueueViewState extends State<AdminOperationsQueueView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;

  List<Map<String, dynamic>> _unassignedBookings = [];
  List<Map<String, dynamic>> _pendingKycDocs = [];
  bool _kycFailed = false;
  bool _payoutsFailed = false;
  List<Map<String, dynamic>> _pendingPayouts = [];

  @override
  void initState() {
    super.initState();
    _loadQueueData();
  }

  Future<void> _loadQueueData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final bookings = await _repository.fetchBookings(status: 'CONFIRMED');
      // Not every role may read KYC: that must not blank the bookings and payouts
      var kycDocs = <Map<String, dynamic>>[];
      var kycFailed = false;
      try {
        kycDocs = await _repository.fetchKycQueue(status: 'PENDING');
      } catch (_) {
        kycFailed = true;
      }
      var payouts = <Map<String, dynamic>>[];
      var payoutsFailed = false;
      try {
        payouts = await _repository.fetchPayouts();
      } catch (_) {
        payoutsFailed = true;
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _unassignedBookings = bookings;
        _pendingKycDocs = kycDocs;
        _kycFailed = kycFailed;
        _payoutsFailed = payoutsFailed;
        _pendingPayouts = payouts.where((p) => p['status'] == 'REQUESTED' || p['status'] == 'PROCESSING').toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Unable to reach backend operations queue service.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return FixKaroErrorState(
        message: _errorMessage!,
        onRetry: _loadQueueData,
      );
    }

    final totalActionItems = _unassignedBookings.length + _pendingKycDocs.length + _pendingPayouts.length;

    return RefreshIndicator(
      onRefresh: _loadQueueData,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // Header Summary Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1F2937)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (totalActionItems > 0 ? const Color(0xFFF59E0B) : const Color(0xFF10B981)).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.rule_folder_rounded,
                    color: totalActionItems > 0 ? const Color(0xFFF59E0B) : const Color(0xFF34D399),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$totalActionItems Operational Action Items',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Centralized work queue requiring manual ops decision, approval, or worker assignment.',
                        style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)),
                  onPressed: _loadQueueData,
                  tooltip: 'Refresh Queue',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section 1: Unassigned Bookings
          _buildQueueSectionHeader(
            title: 'Unassigned Bookings Queue',
            count: _unassignedBookings.length,
            badgeColor: const Color(0xFFEF4444),
            icon: Icons.alt_route_rounded,
          ),
          const SizedBox(height: 12),
          if (_unassignedBookings.isEmpty)
            _buildEmptyQueueCard('All confirmed customer bookings are currently assigned to workers.')
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _unassignedBookings.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
              itemBuilder: (ctx, idx) {
                final b = _unassignedBookings[idx];
                final id = b['id']?.toString() ?? '';
                final ref = b['bookingReference']?.toString() ?? id;
                final totalPaise = (b['totalPaise'] as num?) ?? 0;

                return FixKaroSectionCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.pending_actions_rounded, color: Color(0xFFF59E0B), size: 22),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Booking Reference: $ref', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 2),
                            Text('Amount: ₹${rupeeText(totalPaise / 100)} • Needs Manual Dispatch', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                        child: const Text('HIGH PRIORITY', style: TextStyle(color: Color(0xFFEF4444), fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 24),

          // Section 2: Pending KYC Approvals
          _buildQueueSectionHeader(
            title: 'Pending KYC Review Queue',
            count: _pendingKycDocs.length,
            badgeColor: const Color(0xFFF59E0B),
            icon: Icons.verified_user_rounded,
          ),
          const SizedBox(height: 12),
          if (_kycFailed)
            _buildEmptyQueueCard('KYC not loaded: your role may not allow it, or the server did not answer.')
          else if (_pendingKycDocs.isEmpty)
            _buildEmptyQueueCard('No pending partner verification documents in queue.')
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pendingKycDocs.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
              itemBuilder: (ctx, idx) {
                final doc = _pendingKycDocs[idx];
                final workerId = doc['workerId']?.toString() ?? 'Worker';
                final docType = doc['documentType']?.toString() ?? 'GOVERNMENT_ID';

                return FixKaroSectionCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.badge_rounded, color: Color(0xFF3B82F6), size: 22),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${docType.replaceAll('_', ' ')} Review', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 2),
                            Text('Partner ID: $workerId', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFF59E0B).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                        child: const Text('REQUIRES REVIEW', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 24),

          // Section 3: Pending Payouts
          _buildQueueSectionHeader(
            title: 'Pending Worker Payout Approvals',
            count: _pendingPayouts.length,
            badgeColor: const Color(0xFF10B981),
            icon: Icons.account_balance_wallet_rounded,
          ),
          const SizedBox(height: 12),
          if (_payoutsFailed) ...[
            _buildEmptyQueueCard('Payouts not loaded: your role may not allow it, or the server did not answer.'),
            TextButton(onPressed: _loadQueueData, child: const Text('Retry')),
          ] else if (_pendingPayouts.isEmpty)
            _buildEmptyQueueCard('No pending worker withdrawal payouts awaiting approval.')
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pendingPayouts.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
              itemBuilder: (ctx, idx) {
                final p = _pendingPayouts[idx];
                final workerId = p['workerId']?.toString() ?? 'Worker';
                final amountPaise = (p['amountPaise'] as num?) ?? 0;

                return FixKaroSectionCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.payments_rounded, color: Color(0xFF10B981), size: 22),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Payout Request: ₹${rupeeText(amountPaise / 100)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 2),
                            Text('Partner ID: $workerId', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                        child: const Text('PENDING DISBURSEMENT', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQueueSectionHeader({required String title, required int count, required Color badgeColor, required IconData icon}) {
    return Row(
      children: [
        Icon(icon, color: badgeColor, size: 20),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
          ),
          child: Text('$count', style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 12)),
        ),
      ],
    );
  }

  Widget _buildEmptyQueueCard(String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13))),
        ],
      ),
    );
  }
}
