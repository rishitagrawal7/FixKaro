import 'package:flutter/material.dart';
import '../data/booking_repository.dart';
import '../../../core/services/localization_service.dart';

class TrustWorkerVerificationScreen extends StatefulWidget {
  final String workerId;

  const TrustWorkerVerificationScreen({
    super.key,
    required this.workerId,
  });

  @override
  State<TrustWorkerVerificationScreen> createState() =>
      _TrustWorkerVerificationScreenState();
}

class _TrustWorkerVerificationScreenState
    extends State<TrustWorkerVerificationScreen> {
  final BookingRepository _repo = BookingRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _verificationData;

  @override
  void initState() {
    super.initState();
    _loadVerification();
  }

  Future<void> _loadVerification() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.verifyAssignedWorker(widget.workerId);
      setState(() {
        _verificationData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _showReportDialog() {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(tr('trust_worker_verification.report_suspicious_activity')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('trust_worker_verification.if_this_professional_behaves_unprofessionally'),
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: tr('trust_worker_verification.describe_suspicious_activity'),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('trust_worker_verification.cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () async {
                final desc = reasonController.text.trim();
                if (desc.isNotEmpty) {
                  Navigator.pop(ctx);
                  await _repo.reportSuspiciousWorker(
                    widget.workerId,
                    reason: 'CUSTOMER_TRUST_CONCERN',
                    description: desc,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr('trust_worker_verification.report_submitted_to_trust_safety')),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: Text(tr('trust_worker_verification.submit_report')),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('trust_worker_verification.professional_verification')),
        actions: [
          IconButton(
            tooltip: tr('trust_worker_verification.report_suspicious_activity'),
            icon: const Icon(Icons.report_problem_outlined, color: Colors.red),
            onPressed: _showReportDialog,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _verificationData == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text(tr('trust_worker_verification.error_verifying_professional', {'_error': _error})),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadVerification, child: Text(tr('trust_worker_verification.retry'))),
          ],
        ),
      );
    }

    final data = _verificationData!;
    final name = data['displayName'] ?? tr('trust_worker_verification.verified_partner');
    final code = data['workerCode'] ?? 'FK-PRO';
    final tier = data['verificationTier'] ?? 'VERIFIED';
    final reliability = data['reliabilityScore'] ?? 0;
    final rating = data['rating'] ?? 0.0;
    final totalJobs = data['totalJobsFulfilled'] ?? 0;
    final badges = (data['verifiedBadges'] as List?) ?? [];
    final skills = (data['serviceSkills'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Verified Badge Card
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: Colors.indigo.shade50,
                  child: Icon(Icons.verified_user, color: Colors.indigo.shade700, size: 40),
                ),
                const SizedBox(height: 12),
                Text(
                  name.toString(),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('trust_worker_verification.partner_id', {'code': code}),
                  style: const TextStyle(fontSize: 12, color: Colors.grey, fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle, color: Colors.green, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        tier == 'VERIFIED' ? tr('trust_worker_verification.tier_verified') : tier.toString().replaceAll('_', ' '),
                        style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Safe Public Metrics
        Row(
          children: [
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Text(tr('trust_worker_verification.fmt_rating', {'rating': rating}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(tr('trust_worker_verification.customer_rating'), style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Text(tr('trust_worker_verification.fmt_reliability', {'reliability': reliability}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo)),
                      const SizedBox(height: 2),
                      Text(tr('trust_worker_verification.reliability_score'), style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Text(tr('trust_worker_verification.fmt_totaljobs', {'totalJobs': totalJobs}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green)),
                      const SizedBox(height: 2),
                      Text(tr('trust_worker_verification.jobs_completed'), style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Verification Badges
        Text(tr('trust_worker_verification.verified_trust_badges'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: badges.map((b) {
            return Chip(
              avatar: const Icon(Icons.shield, color: Colors.indigo, size: 16),
              label: Text(b.toString(), style: const TextStyle(fontSize: 12)),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Certified Skills
        Text(tr('trust_worker_verification.certified_competencies'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: skills.map((s) {
            return Chip(
              label: Text(s.toString(), style: const TextStyle(fontSize: 12)),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        // Safety Notice
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: Colors.grey),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('trust_worker_verification.fixkaro_privacy_guarantee_partner_sensitive'),
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
