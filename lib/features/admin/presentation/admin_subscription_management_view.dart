import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminSubscriptionManagementView extends StatefulWidget {
  const AdminSubscriptionManagementView({super.key});

  @override
  State<AdminSubscriptionManagementView> createState() => _AdminSubscriptionManagementViewState();
}

class _AdminSubscriptionManagementViewState extends State<AdminSubscriptionManagementView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _subscribers = [];
  int _selectedTab = 0; // 0: Plans, 1: Subscribers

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
      final results = await Future.wait([
        _repository.fetchMembershipPlans(),
        _repository.fetchMembershipSubscribers(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _plans = results[0];
        _subscribers = results[1];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load membership telemetry.';
        });
      }
    }
  }

  Future<void> _revokeMembership(String id) async {
    await runAdminAction(context, () => _repository.revokeMembership(id),
        failure: 'Membership not revoked', success: 'Membership revoked');
    if (mounted) _loadData();
  }

  Future<void> _openCreatePlanModal() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '999');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Membership Plan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Plan Name', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (₹)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () async {
              if (nameCtrl.text.isEmpty || priceCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, decimal: {'Price': priceCtrl})) return;
              final ok = await _repository.createMembershipPlan(
                name: nameCtrl.text.trim(),
                priceRupees: num.parse(priceCtrl.text.trim()),
                description: descCtrl.text.trim(),
              );
              if (ctx.mounted && ok) {
                Navigator.of(ctx).pop();
                _loadData();
              }
            },
            child: const Text('Create Plan'),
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
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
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
                Text('Subscription & Membership Management Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Membership tier plans, active customer subscriptions, renewals & grant controls', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.star_rounded, size: 18),
              label: const Text('New Membership Plan'),
              onPressed: _openCreatePlanModal,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Row(
          children: [
            ChoiceChip(
              label: Text('Membership Plans (${_plans.length})'),
              selected: _selectedTab == 0,
              onSelected: (sel) => setState(() => _selectedTab = 0),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: Text('Subscribers Directory (${_subscribers.length})'),
              selected: _selectedTab == 1,
              onSelected: (sel) => setState(() => _selectedTab = 1),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (_selectedTab == 0) ...[
          _plans.isEmpty
              ? const FixKaroEmptyState(title: 'No Plans', description: 'No membership plans created.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _plans.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final plan = _plans[idx];
                    final name = plan['name']?.toString() ?? '';
                    final desc = plan['description']?.toString() ?? '';
                    final price = plan['priceRupees'] ?? 0;
                    final period = plan['billingPeriod']?.toString() ?? 'ANNUAL';
                    final subscribersCount = plan['subscriberCount'] ?? 0;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.stars_rounded, color: Colors.amber, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: '₹$price / $period', color: FixKaroDesignSystem.successGreen),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(desc, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                Text('Active Subscribers: $subscribersCount', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ] else ...[
          _subscribers.isEmpty
              ? const FixKaroEmptyState(title: 'No Subscribers', description: 'No active subscribers in directory.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _subscribers.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final sub = _subscribers[idx];
                    final custName = sub['customerName']?.toString() ?? '';
                    final planName = sub['planName']?.toString() ?? '';
                    final status = sub['status']?.toString() ?? 'ACTIVE';
                    final start = sub['startDate']?.toString() ?? '';
                    final end = sub['endDate']?.toString() ?? '';

                    Color statusColor = status == 'ACTIVE' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.person_pin_rounded, color: statusColor, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(custName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: status, color: statusColor),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('Plan: $planName • Valid: $start to $end', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          if (status == 'ACTIVE')
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
                              onPressed: () => _revokeMembership(sub['id']?.toString() ?? ''),
                              child: const Text('Revoke'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ],
      ],
    );
  }
}
