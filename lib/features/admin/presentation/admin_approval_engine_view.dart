import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminApprovalEngineView extends StatefulWidget {
  const AdminApprovalEngineView({super.key});

  @override
  State<AdminApprovalEngineView> createState() => _AdminApprovalEngineViewState();
}

class _AdminApprovalEngineViewState extends State<AdminApprovalEngineView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _approvalRequests = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadApprovals();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadApprovals() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final reqs = await _repository.fetchApprovalRequests();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _approvalRequests = reqs;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load approval workflow requests.';
        });
      }
    }
  }

  Future<void> _openCreateRequestModal() async {
    final entityTypeCtrl = TextEditingController(text: 'REFUND');
    final actionTypeCtrl = TextEditingController(text: 'EXCEPTIONAL_REFUND');
    final reasonCtrl = TextEditingController();
    final amountCtrl = TextEditingController(text: '1500');

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit High-Value Authorization Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: entityTypeCtrl, decoration: const InputDecoration(labelText: 'Entity Type', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: actionTypeCtrl, decoration: const InputDecoration(labelText: 'Action Type', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Justification / Business Reason', border: OutlineInputBorder()), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );

    if (created != true || !mounted) return;

    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) return;

    final amt = int.tryParse(amountCtrl.text.trim()) ?? 0;
    final ok = await _repository.createApprovalRequest(
      entityType: entityTypeCtrl.text.trim(),
      actionType: actionTypeCtrl.text.trim(),
      reason: reason,
      amountRupees: amt,
    );

    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Authorization request submitted to Super Admin queue.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadApprovals();
    }
  }

  Future<void> _processRequest(String id, String decision) async {
    final reasonCtrl = TextEditingController();

    if (decision == 'REJECTED') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject Authorization Request'),
          content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Rejection Reason', border: OutlineInputBorder()), maxLines: 2),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm Rejection'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final ok = await _repository.processApprovalRequest(id, decision: decision, rejectionReason: reasonCtrl.text.trim());
    if (mounted) {
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request marked $decision.'), backgroundColor: FixKaroDesignSystem.successGreen));
        _loadApprovals();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Self-approval denied or request already processed.'), backgroundColor: FixKaroDesignSystem.errorRose));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _approvalRequests.where((r) => r['status'] == 'PENDING').toList();
    final resolved = _approvalRequests.where((r) => r['status'] != 'PENDING').toList();

    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Admin Approval & Business Rule Engine', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    const Text('Multi-level approval workflows, self-approval prevention & authorization history', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
                icon: const Icon(Icons.verified_user_rounded, size: 18),
                label: const Text('New Request'),
                onPressed: _openCreateRequestModal,
              ),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: FixKaroTheme.carbonBlack,
            indicatorColor: FixKaroTheme.carbonBlack,
            tabs: [
              Tab(text: 'Pending Authorization Inbox (${pending.length})'),
              Tab(text: 'Resolved History (${resolved.length})'),
            ],
          ),
        ),
        const Divider(height: 1),

        // Tab View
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
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadApprovals, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Pending
                        pending.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'Approval Inbox Empty', description: 'Zero pending authorization requests requiring decision.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: pending.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final req = pending[idx];
                                  final id = req['id']?.toString() ?? '';
                                  final action = req['actionType']?.toString() ?? '';
                                  final amt = req['amountRupees'] ?? 0;
                                  final reason = req['reason']?.toString() ?? '';

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.gavel_rounded, color: Colors.amber, size: 24),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Action: $action • Amount: ₹$amt', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text('Reason: $reason', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                            ],
                                          ),
                                        ),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                                          icon: const Icon(Icons.check_rounded, size: 16),
                                          label: const Text('Approve'),
                                          onPressed: () => _processRequest(id, 'APPROVED'),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
                                          icon: const Icon(Icons.close_rounded, size: 16),
                                          label: const Text('Reject'),
                                          onPressed: () => _processRequest(id, 'REJECTED'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Tab 2: Resolved
                        resolved.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'History Empty', description: 'No resolved approval requests recorded yet.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: resolved.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final req = resolved[idx];
                                  final status = req['status']?.toString() ?? '';
                                  final action = req['actionType']?.toString() ?? '';
                                  final amt = req['amountRupees'] ?? 0;

                                  Color statusColor = status == 'APPROVED' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(status == 'APPROVED' ? Icons.check_circle_rounded : Icons.cancel_rounded, color: statusColor, size: 20),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('$action • ₹$amt', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text('Reason: ${req['reason']}', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(label: status, color: statusColor),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
        ),
      ],
    );
  }
}
