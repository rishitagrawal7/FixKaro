import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminSubscriptionAmcView extends StatefulWidget {
  const AdminSubscriptionAmcView({super.key});

  @override
  State<AdminSubscriptionAmcView> createState() => _AdminSubscriptionAmcViewState();
}

class _AdminSubscriptionAmcViewState extends State<AdminSubscriptionAmcView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _subscriptions = [];
  String _searchQuery = '';
  String _selectedStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final plans = await _repository.fetchAmcPlans();
    final subs = await _repository.fetchAmcSubscriptions(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      status: _selectedStatus == 'ALL' ? null : _selectedStatus,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _plans = plans;
        _subscriptions = subs;
      });
    }
  }

  void _showCreatePlanDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final visitsCtrl = TextEditingController(text: '4');
    final durationCtrl = TextEditingController(text: '12');
    final descCtrl = TextEditingController();
    final servicesCtrl = TextEditingController(text: 'AC Servicing, Plumbing Inspection');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create Service Subscription / AMC Plan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 450,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Plan Name (e.g. Appliance Care AMC)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Plan Price (₹)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: visitsCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Included Visits', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: durationCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Duration (Months)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: servicesCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Eligible Services (Comma Separated)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Plan Description / Summary', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || priceCtrl.text.trim().isEmpty) return;
                if (!adminNumbersOk(context, whole: {'Price': priceCtrl, 'Included Visits': visitsCtrl, 'Duration (Months)': durationCtrl})) return;
                Navigator.pop(ctx);
                final servicesList = servicesCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                await _repository.createAmcPlan(
                  name: nameCtrl.text.trim(),
                  pricePaise: int.parse(priceCtrl.text.trim()) * 100,
                  includedVisits: int.parse(visitsCtrl.text.trim()),
                  durationMonths: int.parse(durationCtrl.text.trim()),
                  eligibleServices: servicesList,
                  description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                );
                _loadAllData();
              },
              child: const Text('Create Plan'),
            ),
          ],
        );
      },
    );
  }

  void _showRedeemVisitDialog(Map<String, dynamic> sub) {
    final bookingIdCtrl = TextEditingController(text: 'book_${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}');
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Redeem AMC Visit Entitlement', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Customer: ${sub['customerName']} • Plan: ${sub['planName']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Text('Remaining Visits: ${sub['remainingVisits'] ?? (sub['totalVisits'] - sub['usedVisits'])} of ${sub['totalVisits']}', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 16),
              TextField(
                controller: bookingIdCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Redemption Booking ID', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              onPressed: () async {
                if (bookingIdCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await _repository.redeemAmcVisit(sub['id'], bookingId: bookingIdCtrl.text.trim());
                _loadAllData();
              },
              child: const Text('Confirm Visit Redemption'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFF0F172A), body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Service Subscription & AMC Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Annual Maintenance Contracts, visit redemptions & entitlement governance.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  ],
                ),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _showCreatePlanDialog,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Create AMC Plan'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _loadAllData,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF3B82F6),
              labelColor: Colors.white,
              unselectedLabelColor: FixKaroTheme.mutedText,
              tabs: const [
                Tab(text: 'Customer Subscriptions'),
                Tab(text: 'AMC Plans Catalog'),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Customer Subscriptions
                  Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (val) {
                                _searchQuery = val;
                                _loadAllData();
                              },
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Search customer name or AMC plan...',
                                hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                                prefixIcon: const Icon(Icons.search, color: Color(0xFF9CA3AF)),
                                filled: true,
                                fillColor: const Color(0xFF1E293B),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          DropdownButton<String>(
                            value: _selectedStatus,
                            dropdownColor: const Color(0xFF1E293B),
                            style: const TextStyle(color: Colors.white),
                            items: ['ALL', 'ACTIVE', 'PAUSED', 'CANCELLED', 'EXPIRED'].map((e) => DropdownMenuItem(value: e, child: Text('Status: $e'))).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedStatus = val);
                                _loadAllData();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _subscriptions.length,
                          separatorBuilder: (c, i) => const SizedBox(height: 12),
                          itemBuilder: (c, i) {
                            final sub = _subscriptions[i];
                            final customer = sub['customerName']?.toString() ?? 'Customer';
                            final planName = sub['planName']?.toString() ?? 'AMC Plan';
                            final status = sub['status']?.toString() ?? 'ACTIVE';
                            final total = sub['totalVisits'] ?? 4;
                            final used = sub['usedVisits'] ?? 0;
                            final remaining = sub['remainingVisits'] ?? (total - used);
                            final redemptions = (sub['redemptions'] as List?) ?? [];

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.workspace_premium_rounded, color: Color(0xFFF59E0B), size: 24),
                                          const SizedBox(width: 12),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(customer, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                              Text('Plan: $planName', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                            ],
                                          ),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: (status == 'ACTIVE' ? Colors.green : Colors.amber).withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(status, style: TextStyle(color: status == 'ACTIVE' ? const Color(0xFF10B981) : const Color(0xFFF59E0B), fontWeight: FontWeight.bold, fontSize: 11)),
                                          ),
                                          if (status == 'ACTIVE' && remaining > 0) ...[
                                            const SizedBox(width: 12),
                                            ElevatedButton.icon(
                                              onPressed: () => _showRedeemVisitDialog(sub),
                                              icon: const Icon(Icons.build_circle_outlined, size: 16),
                                              label: const Text('Redeem Visit'),
                                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Text('Visits Used: $used / $total', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                      const SizedBox(width: 20),
                                      Text('Entitlement Remaining: $remaining visits', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12)),
                                    ],
                                  ),
                                  if (redemptions.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    const Text('Recent Redemptions:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                    Wrap(
                                      spacing: 8,
                                      children: redemptions.map((r) {
                                        return Chip(
                                          backgroundColor: const Color(0xFF1E293B),
                                          label: Text('Booking: ${r['bookingId']} (${r['date']})', style: const TextStyle(color: Colors.white70, fontSize: 10)),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  // Tab 2: AMC Plans Catalog
                  ListView.separated(
                    itemCount: _plans.length,
                    separatorBuilder: (c, i) => const SizedBox(height: 12),
                    itemBuilder: (c, i) {
                      final plan = _plans[i];
                      final name = plan['name']?.toString() ?? 'Plan';
                      final priceRs = (((plan['pricePaise'] ?? 499900) as num) / 100).toStringAsFixed(0);
                      final visits = plan['includedVisits'] ?? 4;
                      final months = plan['durationMonths'] ?? 12;
                      final services = (plan['eligibleServices'] as List?)?.map((e) => e.toString()).join(', ') ?? 'All Services';

                      return FixKaroSectionCard(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            const Icon(Icons.card_membership_rounded, color: Color(0xFF3B82F6), size: 32),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                  const SizedBox(height: 4),
                                  Text('Price: ₹$priceRs • Duration: $months months • Included Visits: $visits', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12)),
                                  const SizedBox(height: 4),
                                  Text('Eligible Services: $services', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
