import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerInsuranceClaimsScreen extends StatefulWidget {
  const WorkerInsuranceClaimsScreen({super.key});

  @override
  State<WorkerInsuranceClaimsScreen> createState() => _WorkerInsuranceClaimsScreenState();
}

class _WorkerInsuranceClaimsScreenState extends State<WorkerInsuranceClaimsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _policyData;
  List<Map<String, dynamic>> _claims = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final pol = await _repository.fetchInsurancePolicy();
      final clms = await _repository.fetchInsuranceClaims();
      if (mounted) {
        setState(() {
          _policyData = pol['policy'] as Map<String, dynamic>?;
          _claims = clms;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openFileClaimSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => _FileClaimModal(
        onSubmit: (type, amount, desc, hospital) async {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.of(modalCtx).pop();
          final ok = await _repository.createInsuranceClaim(
            claimType: type,
            incidentDate: DateTime.now().toIso8601String(),
            description: desc,
            hospitalOrVendorName: hospital,
            requestedAmountRupees: amount,
          );
          if (mounted) {
            if (ok) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Insurance claim submitted successfully! TPA officer assigned.'),
                  backgroundColor: FixKaroDesignSystem.successGreen,
                ),
              );
              _loadData();
            }
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Insurance & Claims Center'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Active Policy Card
                        _buildPolicyHeroCard(),
                        const SizedBox(height: 20),

                        // Action to file claim
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Claims & Incidents (${_claims.length})',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            ElevatedButton.icon(
                              onPressed: () => _openFileClaimSheet(context),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('File Claim'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Claims List
                        if (_claims.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: FixKaroEmptyState(
                              title: 'No claims reported',
                              description: 'You have not filed any insurance claims. All active jobs are insured automatically under your welfare policy.',
                            ),
                          )
                        else
                          ..._claims.map(_buildClaimCard),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildPolicyHeroCard() {
    final policyNum = _policyData?['policyNumber'] ?? 'FK-INS-2026-ACTIVE';
    final provider = _policyData?['providerName'] ?? 'Care Health Insurance Co-op';
    final status = _policyData?['status'] ?? 'ACTIVE_COVERAGE';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF064E3B), Color(0xFF065F46)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.successGreen,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.toString().replaceAll('_', ' '),
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
              const Spacer(),
              const Icon(Icons.health_and_safety_rounded, color: Colors.white, size: 24),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            '₹5,00,000 Group Accident Cover',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text('Policy: $policyNum • $provider', style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 12)),
          const Divider(height: 24, color: Colors.white24),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _BenefitStat(label: 'Hospital Cash', value: '₹25,000 OPD'),
              _BenefitStat(label: 'Tool Transit', value: '₹15,000 Max'),
              _BenefitStat(label: 'Premium Cost', value: '₹0 (Partner Perk)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClaimCard(Map<String, dynamic> claim) {
    final claimNum = claim['claimNumber'] as String? ?? 'CLM-001';
    final type = claim['claimType'] as String? ?? 'INCIDENT';
    final amount = (claim['requestedAmountRupees'] as num? ?? 0).toDouble();
    final status = claim['status'] as String? ?? 'SUBMITTED';
    final desc = claim['description'] as String? ?? '';
    final timeline = (claim['timeline'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];

    Color statusColor;
    if (status == 'SETTLED' || status == 'APPROVED') {
      statusColor = FixKaroDesignSystem.successGreen;
    } else if (status == 'REJECTED') {
      statusColor = FixKaroDesignSystem.errorRose;
    } else {
      statusColor = FixKaroDesignSystem.warningAmber;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$claimNum • ${type.replaceAll('_', ' ')}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(desc, style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Claim Amount', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                Text('₹${amount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            if (timeline.isNotEmpty) ...[
              const Divider(height: 20),
              const Text('Claim Status Timeline', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...timeline.map((t) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, size: 14, color: FixKaroDesignSystem.successGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${t['title']}: ${t['note']}',
                            style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }
}

class _BenefitStat extends StatelessWidget {
  final String label;
  final String value;
  const _BenefitStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class _FileClaimModal extends StatefulWidget {
  final Function(String type, double amount, String desc, String hospital) onSubmit;
  const _FileClaimModal({required this.onSubmit});

  @override
  State<_FileClaimModal> createState() => _FileClaimModalState();
}

class _FileClaimModalState extends State<_FileClaimModal> {
  String _claimType = 'TOOL_DAMAGE_TRANSIT';
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _vendorCtrl = TextEditingController();

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _vendorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text('File Insurance Claim', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _claimType,
              decoration: const InputDecoration(labelText: 'Claim Type'),
              items: const [
                DropdownMenuItem(value: 'TOOL_DAMAGE_TRANSIT', child: Text('Tool & Equipment Damage in Transit')),
                DropdownMenuItem(value: 'HOSPITALIZATION', child: Text('Emergency Medical / OPD Hospital Cash')),
                DropdownMenuItem(value: 'ACCIDENTAL_INJURY', child: Text('On-Duty Accidental Injury')),
              ],
              onChanged: (v) => setState(() => _claimType = v ?? _claimType),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Claim Amount (₹)', hintText: 'e.g. 4500'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _vendorCtrl,
              decoration: const InputDecoration(labelText: 'Hospital or Repair Vendor Name', hintText: 'e.g. Bosch Service Center'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Incident Description', hintText: 'Provide details about how the incident occurred...'),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                final amt = double.tryParse(_amountCtrl.text) ?? 0;
                if (amt <= 0 || _descCtrl.text.isEmpty || _vendorCtrl.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please fill all fields accurately.')),
                  );
                  return;
                }
                widget.onSubmit(_claimType, amt, _descCtrl.text, _vendorCtrl.text);
              },
              child: const Text('Submit Claim to TPA Desk'),
            ),
          ],
        ),
      ),
    );
  }
}
