import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminWarrantyView extends StatefulWidget {
  const AdminWarrantyView({super.key});

  @override
  State<AdminWarrantyView> createState() => _AdminWarrantyViewState();
}

class _AdminWarrantyViewState extends State<AdminWarrantyView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _claims = [];
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final claims = await _repository.fetchWarrantyClaims();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _claims = claims;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load service warranty claims.';
        });
      }
    }
  }

  Future<void> _handleApproveClaim(String claimId) async {
    final workers = await _repository.fetchWorkers();
    if (!mounted) return;

    final verifiedWorkers = workers.where((w) => w['verificationStatus'] == 'VERIFIED').toList();

    final selectedWorkerId = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Rework & Assign Specialist'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Select a technician to handle post-service rework:'),
              const SizedBox(height: 12),
              if (verifiedWorkers.isEmpty)
                const Text('No verified technicians available.')
              else
                SizedBox(
                  height: 200,
                  child: ListView.builder(
                    itemCount: verifiedWorkers.length,
                    itemBuilder: (context, idx) {
                      final w = verifiedWorkers[idx];
                      return ListTile(
                        title: Text(w['fullName'] ?? 'Technician'),
                        subtitle: Text('Rating: ${w['ratingAvg'] ?? '5.0'} • Jobs: ${w['totalJobs'] ?? 0}'),
                        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                        onTap: () => Navigator.of(ctx).pop(w['id']?.toString()),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel / Assign Later')),
        ],
      ),
    );

    if (!mounted) return;

    final success = await _repository.updateWarrantyClaimStatus(
      claimId,
      status: 'APPROVED',
      workerId: selectedWorkerId,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Warranty rework claim approved.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadData();
    }
  }

  Future<void> _handleRejectClaim(String claimId) async {
    final controller = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Warranty Rework Claim'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter rejection notes for customer notification:'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: 'e.g. Issue outside 30-day warranty window, physical damage caused post-service',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(controller.text.trim());
              }
            },
            child: const Text('Confirm Rejection'),
          ),
        ],
      ),
    );

    if (reason == null || !mounted) return;

    final success = await _repository.updateWarrantyClaimStatus(
      claimId,
      status: 'REJECTED',
      resolutionNotes: reason,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Warranty claim rejected.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _claims.where((c) {
      if (_statusFilter == null) return true;
      return c['status'] == _statusFilter;
    }).toList();

    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Service Warranty & Rework Desk', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    SizedBox(height: 4),
                    Text(
                      'Manage 30-day post-service warranty rework claims, inspect issues, and assign specialists.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh Claims',
                onPressed: _loadData,
              ),
            ],
          ),
        ),

        // Filter Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF0D0E12),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('All Claims'),
                selected: _statusFilter == null,
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = null);
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Submitted'),
                selected: _statusFilter == 'SUBMITTED',
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = 'SUBMITTED');
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Approved'),
                selected: _statusFilter == 'APPROVED',
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = 'APPROVED');
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Rejected'),
                selected: _statusFilter == 'REJECTED',
                onSelected: (val) {
                  if (val) setState(() => _statusFilter = 'REJECTED');
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Body List
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                            onPressed: _loadData,
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Warranty Claims Raised',
                            description: 'Customer rework requests matching your selected filter will appear here.',
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadData,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(20),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (ctx, idx) {
                              final c = filtered[idx];
                              final id = c['id']?.toString() ?? '';
                              final bookingId = c['bookingId']?.toString() ?? '';
                              final category = c['issueCategory']?.toString() ?? 'General';
                              final desc = c['description']?.toString() ?? 'No description provided';
                              final status = c['status']?.toString() ?? 'SUBMITTED';

                              Color statusColor = Colors.amber;
                              if (status == 'APPROVED') statusColor = FixKaroDesignSystem.successGreen;
                              if (status == 'REJECTED') statusColor = FixKaroDesignSystem.errorRose;

                              return FixKaroSectionCard(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: statusColor.withValues(alpha: 0.15),
                                      child: Icon(Icons.build_circle_rounded, color: statusColor),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text('Claim: $id', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(width: 8),
                                              FixKaroStatusBadge(label: status, color: statusColor),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text('Booking Reference: $bookingId', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                          const SizedBox(height: 4),
                                          Text('Issue: $category — $desc', style: const TextStyle(fontSize: 12, color: Color(0xFFF4F4F5))),
                                        ],
                                      ),
                                    ),
                                    if (status == 'SUBMITTED') ...[
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: FixKaroDesignSystem.errorRose,
                                          side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                        ),
                                        onPressed: () => _handleRejectClaim(id),
                                        child: const Text('Reject'),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                                        onPressed: () => _handleApproveClaim(id),
                                        child: const Text('Approve Rework'),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}
