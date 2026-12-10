import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminPartnerAccountsView extends StatefulWidget {
  const AdminPartnerAccountsView({super.key});

  @override
  State<AdminPartnerAccountsView> createState() => _AdminPartnerAccountsViewState();
}

class _AdminPartnerAccountsViewState extends State<AdminPartnerAccountsView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _accounts = [];

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchB2bAccounts();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _accounts = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load B2B partner accounts.';
        });
      }
    }
  }

  Future<void> _toggleAccountStatus(String id, String currentStatus) async {
    final newStatus = currentStatus == 'ACTIVE' ? 'SUSPENDED' : 'ACTIVE';
    final success = await _repository.updateB2bAccountStatus(id, newStatus);
    if (success) _loadAccounts();
  }

  Future<void> _openCreateB2bModal() async {
    final nameCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final gstinCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create B2B Partner Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Company Name', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: contactCtrl, decoration: const InputDecoration(labelText: 'Contact Person', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: gstinCtrl, decoration: const InputDecoration(labelText: 'GSTIN (Optional)', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () async {
              if (nameCtrl.text.isEmpty || contactCtrl.text.isEmpty || emailCtrl.text.isEmpty) return;
              final ok = await _repository.createB2bAccount(
                companyName: nameCtrl.text.trim(),
                contactPerson: contactCtrl.text.trim(),
                email: emailCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                gstin: gstinCtrl.text.trim(),
              );
              if (ctx.mounted && ok) {
                Navigator.of(ctx).pop();
                _loadAccounts();
              }
            },
            child: const Text('Create Account'),
          ),
        ],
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
            ElevatedButton(onPressed: _loadAccounts, child: const Text('Retry')),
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
                Text('Partner & Business Accounts Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('B2B corporate clients, GST billing details, account managers & volume spend analytics', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.business_rounded, size: 18),
              label: const Text('New B2B Account'),
              onPressed: _openCreateB2bModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        _accounts.isEmpty
            ? const FixKaroEmptyState(title: 'No Business Accounts', description: 'No B2B partner accounts registered.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _accounts.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
                itemBuilder: (ctx, idx) {
                  final acc = _accounts[idx];
                  final name = acc['companyName']?.toString() ?? '';
                  final contact = acc['contactPerson']?.toString() ?? '';
                  final email = acc['email']?.toString() ?? '';
                  final gstin = acc['gstin']?.toString() ?? 'N/A';
                  final status = acc['accountStatus']?.toString() ?? 'ACTIVE';
                  final metrics = acc['metrics'] as Map<String, dynamic>?;

                  Color statusColor = status == 'ACTIVE' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(label: status, color: statusColor),
                              ],
                            ),
                            Text('GSTIN: $gstin', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Contact: $contact ($email)', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        if (metrics != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _buildMetricCol('Bookings', '${metrics['totalBookings']}'),
                                _buildMetricCol('Total Spend', '₹${metrics['totalSpendRupees']}'),
                                _buildMetricCol('AOV', '₹${metrics['aovRupees']}'),
                                _buildMetricCol('Active Requests', '${metrics['activeRequests']}'),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), foregroundColor: Colors.white),
                              onPressed: () => _toggleAccountStatus(acc['id']?.toString() ?? '', status),
                              child: Text(status == 'ACTIVE' ? 'Suspend Account' : 'Activate Account'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildMetricCol(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
        const SizedBox(height: 2),
        Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
      ],
    );
  }
}
