import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminRefundPolicyView extends StatefulWidget {
  const AdminRefundPolicyView({super.key});

  @override
  State<AdminRefundPolicyView> createState() => _AdminRefundPolicyViewState();
}

class _AdminRefundPolicyViewState extends State<AdminRefundPolicyView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _policies = [];

  final _bookingIdCtrl = TextEditingController(text: 'bk_noshow_992');
  String _selectedTrigger = 'WORKER_NO_SHOW';
  Map<String, dynamic>? _evaluationResult;

  @override
  void initState() {
    super.initState();
    _loadPolicies();
  }

  Future<void> _loadPolicies() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchCompensationPolicies();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _policies = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load refund & compensation policies.';
        });
      }
    }
  }

  Future<void> _evaluatePolicy() async {
    if (_bookingIdCtrl.text.isEmpty) return;
    final res = await _repository.evaluateCompensationPolicy(
      bookingId: _bookingIdCtrl.text.trim(),
      triggerReason: _selectedTrigger,
      bookingTotalRupees: 1499,
    );
    if (mounted && res != null) {
      setState(() {
        _evaluationResult = res;
      });
    }
  }

  Future<void> _executeCompensation() async {
    if (_evaluationResult == null) return;
    final success = await _repository.executeCompensation(
      bookingId: _evaluationResult!['bookingId']?.toString() ?? '',
      policyId: _evaluationResult!['policyId']?.toString() ?? '',
      refundAmountRupees: _evaluationResult!['eligibleRefundAmountRupees'],
      creditAmountRupees: _evaluationResult!['eligibleCreditAmountRupees'],
      reason: 'Executed by Admin via Policy Engine Console.',
    );

    if (mounted && success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Compensation successfully executed & logged.')),
      );
      setState(() {
        _evaluationResult = null;
      });
    }
  }

  Future<void> _openCreatePolicyModal() async {
    final nameCtrl = TextEditingController();
    final triggerCtrl = TextEditingController(text: 'WORKER_NO_SHOW');
    final refundPctCtrl = TextEditingController(text: '100');
    final maxAmtCtrl = TextEditingController(text: '3000');
    bool reqApp = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Refund/Compensation Policy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Policy Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: triggerCtrl, decoration: const InputDecoration(labelText: 'Trigger Reason (e.g. WORKER_NO_SHOW)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: refundPctCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Refund %', border: OutlineInputBorder()))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: maxAmtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Cap (₹)', border: OutlineInputBorder()))),
                ],
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                title: const Text('Requires Admin Approval'),
                value: reqApp,
                onChanged: (val) => setModalState(() => reqApp = val ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              onPressed: () async {
                if (nameCtrl.text.isEmpty || triggerCtrl.text.isEmpty) return;
                final ok = await _repository.createCompensationPolicy(
                  name: nameCtrl.text.trim(),
                  triggerReason: triggerCtrl.text.trim(),
                  compensationType: 'REFUND_AND_CREDIT',
                  refundPercentage: int.tryParse(refundPctCtrl.text) ?? 100,
                  maxAmountRupees: int.tryParse(maxAmtCtrl.text) ?? 3000,
                  requiresApproval: reqApp,
                );
                if (ctx.mounted && ok) {
                  Navigator.of(ctx).pop();
                  _loadPolicies();
                }
              },
              child: const Text('Create Policy'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadPolicies, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Refund & Compensation Policy Engine', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Rules-driven compensation calculations, eligibility previews & authoritative financial execution', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.policy_rounded, size: 18),
              label: const Text('New Policy'),
              onPressed: _openCreatePolicyModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Policy Evaluation Preview Section
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF334155)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Evaluate Compensation for Booking', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bookingIdCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Booking ID', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedTrigger,
                      decoration: const InputDecoration(labelText: 'Trigger Reason', border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'WORKER_NO_SHOW', child: Text('Worker No-Show')),
                        DropdownMenuItem(value: 'QUALITY_DISPUTE_SUBSTANTIATED', child: Text('Substantiated Quality Dispute')),
                      ],
                      onChanged: (val) => setState(() => _selectedTrigger = val!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                    onPressed: _evaluatePolicy,
                    child: const Text('Evaluate Eligibility'),
                  ),
                ],
              ),
              if (_evaluationResult != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Policy Used: ${_evaluationResult!['policyName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('Explanation: ${_evaluationResult!['explanation']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Eligible Refund: ₹${_evaluationResult!['eligibleRefundAmountRupees']}', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 15)),
                          Text('Eligible Credit: ₹${_evaluationResult!['eligibleCreditAmountRupees']}', style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold, fontSize: 15)),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: _executeCompensation,
                            child: const Text('Execute Compensation'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),

        const Text('Active Compensation Policies', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        _policies.isEmpty
            ? const FixKaroEmptyState(title: 'No Policies', description: 'No compensation policies defined.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _policies.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final pol = _policies[idx];
                  final name = pol['name']?.toString() ?? '';
                  final trigger = pol['triggerReason']?.toString() ?? '';
                  final pct = pol['refundPercentage'] ?? 0;
                  final maxAmt = pol['maxAmountRupees'] ?? 0;
                  final reqApp = pol['requiresApproval'] == true;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_user_rounded, color: FixKaroDesignSystem.successGreen, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('Trigger: $trigger • Refund: $pct% (Max ₹$maxAmt)', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (reqApp)
                          const FixKaroStatusBadge(label: 'REQUIRES APPROVAL', color: Colors.amber),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }
}
