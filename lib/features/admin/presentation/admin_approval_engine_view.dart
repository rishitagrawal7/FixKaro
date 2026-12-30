import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/services/localization_service.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

/// The rupee amount the guard checked (paise / 100 when the server sends only paise); what the card shows.
num approvalDisplayRupees(Map<String, dynamic> req) {
  num? asNum(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.trim());
  final rupees = asNum(req['amountRupees']);
  if (rupees != null && rupees.isFinite && rupees != 0) return rupees;
  final paise = asNum(req['amountPaise']) ?? asNum(req['differencePaise'])?.abs() ?? asNum(req['diffPaise'])?.abs();
  if (paise == null || !paise.isFinite) return rupees ?? 0;
  final value = paise / 100;
  return value == value.truncateToDouble() ? value.toInt() : value;
}

/// Money approvals (refund, payout, price) need a real amount: missing, zero, not a number, or rupees and
/// paise from the server that disagree all block Approve. Returns null when the request may be approved.
String? approvalAmountProblem(Map<String, dynamic> req) {
  final kind = '${req['entityType'] ?? ''} ${req['actionType'] ?? ''}'.toUpperCase();
  final isMoney = RegExp('REFUND|PAYOUT|PRICE|COMPENSATION|WALLET|CREDIT').hasMatch(kind);
  if (!isMoney) return null;
  num? asNum(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.trim());
  // The server stores money approvals in paise (amountPaise; price changes: differencePaise / diffPaise).
  // Its list still sends amountRupees: 0 for them until the backend adds the paise figure (Agent 2).
  final rawRupees = asNum(req['amountRupees']);
  final paise = asNum(req['amountPaise']) ?? asNum(req['differencePaise'])?.abs() ?? asNum(req['diffPaise'])?.abs();
  // The server acts on paise (refund/payout: payload.amountPaise || 0; ADJUST_PRICE: newTotalPaise): rupees alone would record Rs 0
  if (paise == null) return 'missing';
  // A 0 next to a real paise figure is the mapper's default, not a second amount
  final rupees = rawRupees == 0 ? null : rawRupees;
  final value = rupees ?? paise / 100;
  if (!value.isFinite || value <= 0) return 'missing';
  if (!paise.isFinite) return 'mismatch';
  if (rupees != null && !(rupees * 100).isFinite) return 'mismatch';
  if (rupees != null && (rupees * 100).round() != paise.round()) return 'mismatch';
  return null;
}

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

  /// Requests the server has already refused this admin as over the founder's limit.
  final Set<String> _refusedAsFounderOnly = {};

  /// Requests with a decision on its way: a second tap sends nothing.
  final Set<String> _deciding = {};

  /// True when only the founder may approve [req] and this admin is not the founder.
  bool _founderOnly(Map<String, dynamic> req) {
    final founder = _repository.adminContextNotifier.value?.isSuperAdmin == true ||
        (_repository.currentAdminNotifier.value?.isSuperAdmin ?? false);
    if (founder) return false;
    final id = req['id']?.toString() ?? '';
    // An APR-ADJ- refund is written only when it is over the founder's limit. A bonus can be over
    // only for that day, so those are left to the server's answer. Catalogue prices are the founder's.
    return req['founderOnly'] == true ||
        _refusedAsFounderOnly.contains(id) ||
        (id.startsWith('APR-ADJ-') && req['entityType'] == 'PAYMENT_REFUND') ||
        const {'SERVICE_PRICE_CHANGE', 'SERVICE_BULK_PRICE_CHANGE'}.contains(req['entityType']);
  }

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
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );

    if (created != true || !mounted) return;

    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) return;

    if (!adminNumbersOk(context, whole: {'Amount': amountCtrl})) return;
    final amt = int.parse(amountCtrl.text.trim());
    final ok = await _repository.createApprovalRequest(
      entityType: entityTypeCtrl.text.trim(),
      actionType: actionTypeCtrl.text.trim(),
      reason: reason,
      amountRupees: amt,
    );

    if (mounted && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The request was not submitted. Please try again.'), backgroundColor: FixKaroDesignSystem.errorRose));
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Authorization request submitted to Super Admin queue.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadApprovals();
    }
  }

  Future<void> _processRequest(String id, String decision) async {
    if (_deciding.contains(id)) return;
    // Never send an approve for a money request whose amount is missing or inconsistent
    if (decision == 'APPROVED') {
      final req = _approvalRequests.firstWhere((r) => r['id']?.toString() == id, orElse: () => const {});
      if (req.isEmpty || approvalAmountProblem(req) != null) return;
    }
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

    setState(() => _deciding.add(id));
    final status = await _repository.processApprovalRequest(id, decision: decision, rejectionReason: reasonCtrl.text.trim());
    if (mounted) {
      setState(() {
        _deciding.remove(id);
        if (status == null && _repository.lastApprovalErrorCode == 'FOUNDER_APPROVAL_REQUIRED') _refusedAsFounderOnly.add(id);
      });
      if (status == 'APPROVED_PENDING') {
        // Approved, but the refund/payout did not go through: never shown as done (TG-26)
        // The server's own advice decides what staff may do (it may say: never pay this by hand)
        final next = _repository.lastApprovalNextStep;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          key: const Key('approval_not_paid'),
          duration: const Duration(seconds: 12),
          content: Text('Approved, but NOT paid yet. ${next ?? 'Check it in Money Hub before doing anything else; do not pay by hand.'}'),
          backgroundColor: FixKaroDesignSystem.warningAmber,
        ));
        _loadApprovals();
      } else if (status != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request marked $status.'), backgroundColor: FixKaroDesignSystem.successGreen));
        _loadApprovals();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_repository.lastApprovalError ?? 'The request could not be processed. Please try again.'), backgroundColor: FixKaroDesignSystem.errorRose));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // The server says PENDING_APPROVAL (older rows: PENDING); either needs a decision
    bool isPending(Map<String, dynamic> r) => const {'PENDING', 'PENDING_APPROVAL'}.contains(r['status']);
    final pending = _approvalRequests.where(isPending).toList();
    final resolved = _approvalRequests.where((r) => !isPending(r)).toList();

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Admin Approval & Business Rule Engine', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    const Text('Multi-level approval workflows, self-approval prevention & authorization history', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                icon: const Icon(Icons.verified_user_rounded, size: 18),
                label: const Text('New Request'),
                onPressed: _openCreateRequestModal,
              ),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: const Color(0xFF0D0E12),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: const Color(0xFF9CA3AF),
            indicatorColor: const Color(0xFFD5B572),
            tabs: [
              Tab(text: 'Pending Authorization Inbox (${pending.length})'),
              Tab(text: 'Resolved History (${resolved.length})'),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1F2937)),

        // Tab View
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? FixKaroErrorState(message: _errorMessage!, onRetry: _loadApprovals)
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Pending
                        pending.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(20),
                                child: FixKaroEmptyState(
                                  icon: Icons.verified_user_outlined,
                                  title: 'Approval Inbox Empty',
                                  description: 'Zero pending authorization requests requiring decision.',
                                  action: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD5B572),
                                      foregroundColor: const Color(0xFF08080A),
                                    ),
                                    icon: const Icon(Icons.add_moderator_rounded, size: 16),
                                    label: const Text('New Request'),
                                    onPressed: _openCreateRequestModal,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: pending.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final req = pending[idx];
                                  final id = req['id']?.toString() ?? '';
                                  final action = req['actionType']?.toString() ?? '';
                                  final amt = approvalDisplayRupees(req);
                                  final reason = req['reason']?.toString() ?? '';
                                  final amountProblem = approvalAmountProblem(req);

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
                                              Text('Action: $action • Amount: ${amt == 0 ? '—' : '₹$amt'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text('Reason: $reason', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                              if (amountProblem != null)
                                                Text(
                                                  tr('approval.amount_missing'),
                                                  key: Key('approval_amount_blocked_$id'),
                                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (_founderOnly(req))
                                          Text('Founder only', key: Key('approval_founder_only_$id'), style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold))
                                        else
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                                            icon: const Icon(Icons.check_rounded, size: 16),
                                            label: const Text('Approve'),
                                            onPressed: amountProblem != null || _deciding.contains(id) ? null : () => _processRequest(id, 'APPROVED'),
                                          ),
                                        const SizedBox(width: 8),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
                                          icon: const Icon(Icons.close_rounded, size: 16),
                                          label: const Text('Reject'),
                                          onPressed: _deciding.contains(id) ? null : () => _processRequest(id, 'REJECTED'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Tab 2: Resolved
                        resolved.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(20),
                                child: FixKaroEmptyState(
                                  icon: Icons.history_rounded,
                                  title: 'History Empty',
                                  description: 'No resolved approval requests recorded yet.',
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: resolved.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final req = resolved[idx];
                                  final status = req['status']?.toString() ?? '';
                                  final action = req['actionType']?.toString() ?? '';
                                  final amt = approvalDisplayRupees(req);

                                  // APPROVED_PENDING: approved but not paid yet, never shown as done
                                  final Color statusColor = status == 'APPROVED'
                                      ? FixKaroDesignSystem.successGreen
                                      : status == 'APPROVED_PENDING'
                                          ? FixKaroDesignSystem.warningAmber
                                          : FixKaroDesignSystem.errorRose;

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
                                              Text('$action • ${amt == 0 ? '—' : '₹$amt'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text('Reason: ${req['reason']}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(label: status == 'APPROVED_PENDING' ? 'APPROVED - NOT PAID' : status, color: statusColor),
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
