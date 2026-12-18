import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_user_sessions_dialog.dart';

class AdminCustomersView extends StatefulWidget {
  const AdminCustomersView({
    super.key,
    this.initialCustomers,
  });

  final List<Map<String, dynamic>>? initialCustomers;

  @override
  State<AdminCustomersView> createState() => _AdminCustomersViewState();
}

class _AdminCustomersViewState extends State<AdminCustomersView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _customers = [];
  Map<String, dynamic> _metrics = {};
  String _searchQuery = '';
  String _selectedStatusFilter = 'ALL';
  bool _hideTestCustomers = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomers != null) {
      _customers = widget.initialCustomers!;
      _isLoading = false;
    } else {
      _loadCustomers();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final payload = await _repository.fetchCustomersPayload(
        query: _searchQuery,
        statusFilter: _selectedStatusFilter,
      );

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        final data = payload['data'];
        if (data is List) {
          _customers = data.map((e) => e as Map<String, dynamic>).toList();
        } else {
          _customers = [];
        }
        if (payload['metrics'] is Map<String, dynamic>) {
          _metrics = payload['metrics'] as Map<String, dynamic>;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load customer operations directory.';
        });
      }
    }
  }

  void _openCustomerDetail(String customerId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CustomerOperationsDetailSheet(
        customerId: customerId,
        onStatusChanged: _loadCustomers,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCust = _metrics['totalCustomers'] ?? _customers.length;
    final activeCust = _metrics['activeCustomers'] ?? _customers.where((c) => c['isActive'] != false).length;
    final blockedCust = _metrics['blockedCustomers'] ?? _customers.where((c) => c['isActive'] == false).length;
    final newCust = _metrics['newCustomers'] ?? 0;
    final activeJobsCust = _metrics['activeBookingsCount'] ?? 0;

    return Column(
      children: [
        // Top Operational Metrics Bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final isNarrow = constraints.maxWidth < 700;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _buildMetricCard('Total Customers', '$totalCust', Icons.people_outline, const Color(0xFFF4F4F5), isNarrow),
                  _buildMetricCard('Active Accounts', '$activeCust', Icons.check_circle_outline, FixKaroDesignSystem.successGreen, isNarrow),
                  _buildMetricCard('New (30d)', '$newCust', Icons.person_add_alt_rounded, FixKaroTheme.softFawn, isNarrow),
                  _buildMetricCard('Blocked / Suspended', '$blockedCust', Icons.block_rounded, FixKaroDesignSystem.errorRose, isNarrow),
                  _buildMetricCard('Active Jobs', '$activeJobsCust', Icons.work_outline, FixKaroDesignSystem.warningAmber, isNarrow),
                ],
              );
            },
          ),
        ),
        const Divider(height: 1),

        // Search & Filter Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search by customer name, phone, email, or Customer ID...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) {
                        _searchQuery = val;
                        _loadCustomers();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Refresh Directory',
                    onPressed: _loadCustomers,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Filter Chips Row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    const Text('Filter Status: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF9CA3AF))),
                    const SizedBox(width: 8),
                    _buildFilterChip('ALL', 'All Accounts'),
                    const SizedBox(width: 6),
                    _buildFilterChip('ACTIVE', 'Active Only'),
                    const SizedBox(width: 6),
                    _buildFilterChip('NEW', 'New Registrations'),
                    const SizedBox(width: 6),
                    _buildFilterChip('BLOCKED', 'Blocked / Suspended'),
                    const SizedBox(width: 12),
                    FilterChip(
                      label: const Text('Hide Test Customers', style: TextStyle(fontSize: 12)),
                      selected: _hideTestCustomers,
                      selectedColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                      checkmarkColor: FixKaroTheme.softFawn,
                      onSelected: (val) => setState(() => _hideTestCustomers = val),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Customers List Body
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
                          Text(
                            _errorMessage!,
                            style: const TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1F2937),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _loadCustomers,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : _customers.isEmpty
                      ? Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF1F2937)),
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.people_outline_rounded, color: Color(0xFF71717A), size: 36),
                                SizedBox(height: 12),
                                Text(
                                  'No Customer Records Found',
                                  style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'No registered customer accounts matched your search and filter criteria.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: _customers.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final c = _customers[index];
                            final searchName = (c['name'] ?? c['fullName'] ?? '').toString().toLowerCase();
                            final searchPhone = (c['phone'] ?? '').toString();
                            final isTest = searchName.contains('test') || searchPhone.contains('99999') || searchPhone.contains('00000');
                            if (_hideTestCustomers && isTest) return const SizedBox.shrink();
                            final id = c['id']?.toString() ?? '';
                            final name = c['fullName']?.toString() ?? 'Customer';
                            final email = c['email']?.toString() ?? 'No email';
                            final phone = c['phone']?.toString() ?? 'No phone';
                            final isActive = c['isActive'] != false;
                            final totalBookings = c['totalBookings'] ?? 0;
                            final totalSpent = (c['totalSpent'] as num?)?.toDouble() ?? 0.0;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: isActive
                                        ? FixKaroTheme.softFawn.withValues(alpha: 0.2)
                                        : FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                                    child: Text(
                                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'C',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isActive ? FixKaroTheme.carbonBlack : FixKaroDesignSystem.errorRose,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                            const SizedBox(width: 8),
                                            FixKaroStatusBadge(
                                              label: isActive ? 'ACTIVE' : 'BLOCKED',
                                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Customer ID: $id', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 16,
                                          runSpacing: 4,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF9CA3AF)),
                                                const SizedBox(width: 4),
                                                Text(phone, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                              ],
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.email_outlined, size: 14, color: Color(0xFF9CA3AF)),
                                                const SizedBox(width: 4),
                                                Text(email, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                                              ],
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.shopping_bag_outlined, size: 14, color: FixKaroTheme.softFawn),
                                                const SizedBox(width: 4),
                                                Text('$totalBookings Bookings • ₹${totalSpent.toStringAsFixed(0)} spent',
                                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFF4F4F5))),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: () => _openCustomerDetail(id),
                                    icon: const Icon(Icons.manage_accounts_rounded, size: 16),
                                    label: const Text('Inspect Profile', style: TextStyle(fontSize: 13)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _selectedStatusFilter == value;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
      selected: isSelected,
      selectedColor: FixKaroTheme.carbonBlack,
      labelStyle: TextStyle(color: isSelected ? Colors.white : FixKaroTheme.carbonBlack),
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedStatusFilter = value;
          });
          _loadCustomers();
        }
      },
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color, bool isNarrow) {
    return Container(
      width: isNarrow ? double.infinity : 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
                Text(title, overflow: TextOverflow.ellipsis, maxLines: 1, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER OPERATIONS PROFILE DETAIL SHEET
// ─────────────────────────────────────────────────────────────────────────────
class CustomerOperationsDetailSheet extends StatefulWidget {
  const CustomerOperationsDetailSheet({
    super.key,
    required this.customerId,
    required this.onStatusChanged,
  });

  final String customerId;
  final VoidCallback onStatusChanged;

  @override
  State<CustomerOperationsDetailSheet> createState() => _CustomerOperationsDetailSheetState();
}

class _CustomerOperationsDetailSheetState extends State<CustomerOperationsDetailSheet> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _detail;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadDetail();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final data = await _repository.fetchCustomerDetail(widget.customerId);
    if (!mounted) return;

    if (data != null) {
      setState(() {
        _isLoading = false;
        _detail = data;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load customer profile detail.';
      });
    }
  }

  Future<void> _handleAccountAction(String targetStatus) async {
    final actionLabel = targetStatus == 'ACTIVE' ? 'Unblock' : 'Block';
    final reasonController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$actionLabel Customer Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to $actionLabel this customer account?'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason for Administrative Action',
                hintText: 'Enter internal audit note / operational reason...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: targetStatus == 'ACTIVE' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('$actionLabel Customer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.updateCustomerStatus(
        widget.customerId,
        targetStatus,
        reason: reasonController.text.trim(),
      );

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Customer status updated to $targetStatus successfully.')),
        );
        widget.onStatusChanged();
        _loadDetail();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update customer account status.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Color(0xFF111827),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!))
              : _buildProfileContent(),
    );
  }

  Widget _buildProfileContent() {
    final profile = (_detail?['profile'] as Map<String, dynamic>?) ?? {};
    final stats = (_detail?['stats'] as Map<String, dynamic>?) ?? {};
    final addresses = ((_detail?['addresses'] as List?) ?? []).cast<Map<String, dynamic>>();
    final bookings = ((_detail?['bookings'] as List?) ?? []).cast<Map<String, dynamic>>();
    final payments = ((_detail?['payments'] as List?) ?? []).cast<Map<String, dynamic>>();
    final activity = ((_detail?['activityTimeline'] as List?) ?? []).cast<Map<String, dynamic>>();
    final tickets = ((_detail?['supportTickets'] as List?) ?? []).cast<Map<String, dynamic>>();

    final name = profile['fullName']?.toString() ?? 'Customer';
    final phone = profile['phone']?.toString() ?? 'N/A';
    final email = profile['email']?.toString() ?? 'N/A';
    final isActive = profile['isActive'] != false;

    return Column(
      children: [
        // Sheet Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                    child: Text(name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'C',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFF4F4F5))),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 10),
                            FixKaroStatusBadge(
                              label: isActive ? 'ACTIVE' : 'BLOCKED',
                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Phone: $phone • Email: $email', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                        Text('Customer ID: ${widget.customerId}', style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _handleAccountAction(isActive ? 'BLOCKED' : 'ACTIVE'),
                    icon: Icon(isActive ? Icons.block : Icons.check_circle, size: 16),
                    label: Text(isActive ? 'Block Account' : 'Unblock Account'),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('admin_customer_sessions_btn'),
                    tooltip: 'Sessions and devices',
                    onPressed: () => AdminUserSessionsDialog.show(context, kind: 'customers', id: widget.customerId),
                    icon: const Icon(Icons.devices_rounded),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Tab Selector
              TabBar(
                controller: _tabController,
                labelColor: FixKaroTheme.carbonBlack,
                unselectedLabelColor: FixKaroTheme.mutedText,
                indicatorColor: FixKaroTheme.softFawn,
                isScrollable: true,
                tabs: const [
                  Tab(text: 'Overview & Addresses'),
                  Tab(text: 'Bookings History'),
                  Tab(text: 'Payments & Refunds'),
                  Tab(text: 'Activity Timeline'),
                  Tab(text: 'Support & Disputes'),
                ],
              ),
            ],
          ),
        ),

        // Tab Views
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildOverviewTab(stats, addresses),
              _buildBookingsTab(bookings),
              _buildPaymentsTab(payments),
              _buildActivityTab(activity),
              _buildSupportTab(tickets),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewTab(Map<String, dynamic> stats, List<Map<String, dynamic>> addresses) {
    final totalSpent = (stats['totalSpent'] as num?)?.toDouble() ?? 0.0;
    final totalBookings = stats['totalBookings'] ?? 0;
    final activeBookings = stats['activeBookings'] ?? 0;
    final completedBookings = stats['completedBookings'] ?? 0;
    final cancelledBookings = stats['cancelledBookings'] ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Operational Summary & Stats', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildStatChip('Total Lifetime Spent', '₹${totalSpent.toStringAsFixed(0)}', FixKaroTheme.softFawn),
              _buildStatChip('Total Bookings', '$totalBookings', FixKaroTheme.carbonBlack),
              _buildStatChip('Active Jobs', '$activeBookings', FixKaroDesignSystem.warningAmber),
              _buildStatChip('Completed Jobs', '$completedBookings', FixKaroDesignSystem.successGreen),
              _buildStatChip('Cancelled Jobs', '$cancelledBookings', FixKaroDesignSystem.errorRose),
            ],
          ),
          const SizedBox(height: 24),
          const Text('Saved Customer Addresses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          addresses.isEmpty
              ? const Text('No saved addresses found for this customer.', style: TextStyle(color: Color(0xFF9CA3AF)))
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: addresses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final a = addresses[idx];
                    return FixKaroSectionCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined, color: FixKaroTheme.softFawn),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(a['addressLabel']?.toString() ?? 'Address', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    if (a['isDefault'] == true) ...[
                                      const SizedBox(width: 8),
                                      const FixKaroStatusBadge(label: 'DEFAULT', color: FixKaroTheme.softFawn),
                                    ],
                                  ],
                                ),
                                Text('${a['fullAddress'] ?? ''}, PIN: ${a['pincode'] ?? ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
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
    );
  }

  Widget _buildBookingsTab(List<Map<String, dynamic>> bookings) {
    if (bookings.isEmpty) {
      return const Center(child: Text('No booking records found for this customer.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: bookings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final b = bookings[idx];
        return FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(b['serviceName']?.toString() ?? 'Service', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(width: 8),
                        FixKaroStatusBadge(
                          label: b['status']?.toString() ?? 'PENDING',
                          color: b['status'] == 'COMPLETED'
                              ? FixKaroDesignSystem.successGreen
                              : (b['status'] == 'CANCELLED' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.warningAmber),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Worker: ${b['workerName'] ?? 'Unassigned'} • Scheduled: ${b['scheduledAt'] ?? 'Flexible'}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              Text('₹${b['totalPrice'] ?? 0}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF4F4F5))),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaymentsTab(List<Map<String, dynamic>> payments) {
    if (payments.isEmpty) {
      return const Center(child: Text('No payment transaction history found.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: payments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final p = payments[idx];
        return FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.payment_rounded, color: FixKaroTheme.softFawn),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Payment ID: ${p['id']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    Text('Razorpay Ref: ${p['razorpayPaymentId'] ?? 'N/A'}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('₹${p['amount'] ?? 0}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  FixKaroStatusBadge(
                    label: p['status']?.toString() ?? 'PENDING',
                    color: p['status'] == 'CAPTURED' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActivityTab(List<Map<String, dynamic>> activity) {
    if (activity.isEmpty) {
      return const Center(child: Text('No activity records available.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: activity.length,
      itemBuilder: (ctx, idx) {
        final act = activity[idx];
        return ListTile(
          leading: const Icon(Icons.history_rounded, color: FixKaroTheme.softFawn),
          title: Text(act['description']?.toString() ?? 'Activity', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          subtitle: Text(act['timestamp']?.toString() ?? '', style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
        );
      },
    );
  }

  Widget _buildSupportTab(List<Map<String, dynamic>> tickets) {
    if (tickets.isEmpty) {
      return const Center(child: Text('No open or past support issues found for this customer.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: tickets.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final t = tickets[idx];
        return FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.support_agent_rounded, color: FixKaroDesignSystem.warningAmber),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ticket #${t['ticketNumber'] ?? t['id']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(t['subject']?.toString() ?? 'Issue', style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              FixKaroStatusBadge(
                label: t['status']?.toString() ?? 'OPEN',
                color: FixKaroDesignSystem.warningAmber,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatChip(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          Text(title, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }
}
