import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

const List<String> kRbacModules = [
  'dashboard',
  'bookings',
  'dispatch',
  'workers',
  'kyc',
  'customers',
  'services',
  'pricing',
  'coupons',
  'payments',
  'payouts',
  'cash_collection',
  'refunds',
  'reviews',
  'notifications',
  'banners',
  'app_config',
  'support',
  'disputes',
  'settings',
  'controls',
  'staff',
  'roles',
  'audit_logs',
  'reports'
];

const List<String> kRbacActions = [
  'view',
  'create',
  'edit',
  'delete',
  'approve',
  'export',
  'reveal_pii'
];

const List<String> kPresetRoles = [
  'SUPER_ADMIN',
  'ADMIN',
  'FINANCE',
  'OPS',
  'SUPPORT',
  'CONTENT',
  'STAFF',
];

/// Normalises a raw DB role string to a known preset for DROPDOWN use only.
/// Does NOT collapse custom roles — call [resolveRoleLabel] for display.
String normaliseRole(String? raw) {
  final r = (raw ?? '').toUpperCase().trim();
  if (r.isEmpty) return 'OPS';
  if (r == 'SUPERADMIN') return 'SUPER_ADMIN';
  // If it matches any known preset exactly, keep it
  const known = ['SUPER_ADMIN', 'ADMIN', 'FINANCE', 'OPS', 'SUPPORT', 'CONTENT', 'STAFF'];
  if (known.contains(r)) return r;
  // Otherwise return as-is so caller can handle it (custom role name)
  return r;
}

/// Resolves a role string to a human-readable label.
/// Looks up [rolesList] (from GET /governance/roles) first;
/// falls back to the raw value or "Custom Role" if unrecognised.
String resolveRoleLabel(String? raw, List<Map<String, dynamic>> rolesList) {
  final r = (raw ?? '').trim();
  if (r.isEmpty) return 'Unknown';
  // Check if it's a known preset
  const presets = ['SUPER_ADMIN', 'ADMIN', 'FINANCE', 'OPS', 'SUPPORT', 'CONTENT', 'STAFF'];
  if (presets.contains(r.toUpperCase())) return r.toUpperCase();
  // Try to find in DB roles list by name or id
  for (final rl in rolesList) {
    if ((rl['name']?.toString() ?? '').toUpperCase() == r.toUpperCase() || rl['id']?.toString() == r) {
      return rl['name']?.toString() ?? r;
    }
  }
  // Legacy STAFFROLE_ prefix: strip prefix and show as custom label
  if (r.toUpperCase().startsWith('STAFFROLE_')) {
    final stripped = r.substring('STAFFROLE_'.length);
    return stripped.isNotEmpty ? stripped : 'Custom Role';
  }
  return r.isNotEmpty ? r : 'Custom Role';
}

/// Returns a de-duplicated items list that always contains [currentValue].
List<DropdownMenuItem<String>> buildRoleDropdownItems(
  String currentValue, {
  bool includeSuperAdmin = false,
}) {
  final base = <String>[
    if (includeSuperAdmin) 'SUPER_ADMIN',
    'ADMIN',
    'FINANCE',
    'OPS',
    'SUPPORT',
    'CONTENT',
    'STAFF',
  ];
  if (!base.contains(currentValue)) base.add(currentValue);

  final labels = <String, String>{
    'SUPER_ADMIN': 'SUPER_ADMIN (Root)',
    'ADMIN': 'ADMIN (Full Operational)',
    'FINANCE': 'FINANCE (Money & Reports)',
    'OPS': 'OPS (Bookings & Dispatch)',
    'SUPPORT': 'SUPPORT (Disputes & Tickets)',
    'CONTENT': 'CONTENT (Banners & Catalog)',
    'STAFF': 'STAFF (Custom Permissions)',
  };

  return base.map((r) {
    return DropdownMenuItem<String>(
      value: r,
      child: Text(labels[r] ?? r),
    );
  }).toList();
}

Set<String> computePresetPermissions(String role) {
  final r = role.toUpperCase().trim();
  final perms = <String>{};

  if (r == 'SUPER_ADMIN') {
    perms.add('*');
    for (final m in kRbacModules) {
      for (final a in kRbacActions) {
        perms.add('$m:$a');
      }
    }
    return perms;
  }

  if (r == 'ADMIN') {
    for (final m in kRbacModules) {
      if (m == 'roles' || m == 'controls') continue;
      for (final a in kRbacActions) {
        if (m == 'settings' && (a == 'edit' || a == 'delete')) continue;
        perms.add('$m:$a');
      }
    }
    return perms;
  }

  if (r == 'FINANCE') {
    const moneyMods = ['payments', 'payouts', 'cash_collection', 'refunds', 'pricing', 'coupons'];
    for (final m in moneyMods) {
      for (final a in kRbacActions) {
        perms.add('$m:$a');
      }
    }
    for (final a in kRbacActions) {
      perms.add('reports:$a');
    }
    perms.add('dashboard:view');
    perms.add('audit_logs:view');
    return perms;
  }

  if (r == 'OPS') {
    const opsMods = ['bookings', 'dispatch', 'workers', 'customers', 'kyc'];
    for (final m in opsMods) {
      for (final a in kRbacActions) {
        perms.add('$m:$a');
      }
    }
    perms.add('dashboard:view');
    perms.add('support:view');
    perms.add('disputes:view');
    perms.add('reviews:view');
    perms.add('notifications:view');
    perms.add('reports:view');
    return perms;
  }

  if (r == 'SUPPORT') {
    for (final a in kRbacActions) {
      perms.add('support:$a');
      perms.add('disputes:$a');
    }
    perms.add('customers:view');
    perms.add('customers:reveal_pii');
    perms.add('bookings:view');
    perms.add('reviews:view');
    perms.add('refunds:view');
    perms.add('refunds:create');
    perms.add('dashboard:view');
    return perms;
  }

  if (r == 'CONTENT') {
    for (final a in kRbacActions) {
      perms.add('banners:$a');
      perms.add('notifications:$a');
      perms.add('app_config:$a');
    }
    perms.add('services:view');
    perms.add('services:create');
    perms.add('services:edit');
    perms.add('dashboard:view');
    return perms;
  }

  return perms;
}

class AdminStaffView extends StatefulWidget {
  const AdminStaffView({
    super.key,
    this.initialStaff,
  });

  final List<Map<String, dynamic>>? initialStaff;

  @override
  State<AdminStaffView> createState() => _AdminStaffViewState();
}

class _AdminStaffViewState extends State<AdminStaffView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _staffList = [];
  List<Map<String, dynamic>> _rolesList = [];
  bool _rolesLoading = false;
  String? _rolesError;
  String _searchQuery = '';
  String _roleFilter = 'ALL';
  String _statusFilter = 'ALL';
  bool _hideTestAccounts = true;
  int _currentPage = 1;
  static const int _pageSize = 20;
  final Set<String> _selectedStaffIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 2 && _rolesList.isEmpty && !_rolesLoading) {
        _loadRoles();
      }
    });
    if (widget.initialStaff != null) {
      _staffList = widget.initialStaff!;
      _isLoading = false;
    } else {
      _loadData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRoles() async {
    setState(() {
      _rolesLoading = true;
      _rolesError = null;
    });
    try {
      final roles = await _repository.fetchAdminRoles();
      if (!mounted) return;
      setState(() {
        _rolesList = roles;
        _rolesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _rolesLoading = false;
        _rolesError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final staff = await _repository.fetchStaffMembers(
        search: _searchQuery,
        role: _roleFilter,
        status: _statusFilter,
        hideTest: _hideTestAccounts,
      );
      await _repository.fetchSystemPermissionsCatalog();
      if (_rolesList.isEmpty) {
        _repository.fetchAdminRoles().then((roles) {
          if (mounted) setState(() => _rolesList = roles);
        }).catchError((_) {});
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _staffList = staff;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _openCreateStaffModal() {
    showDialog(
      context: context,
      builder: (_) => CreateStaffDialog(onStaffCreated: _loadData),
    );
  }

  void _openStaffAccessSheet(String staffId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StaffAccessControlSheet(
        staffId: staffId,
        onChanged: _loadData,
      ),
    );
  }

  Future<void> _bulkDisableTestAccounts() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Bulk Disable Test Accounts', style: TextStyle(color: Colors.white)),
        content: const Text(
          'This will soft-disable test and seed accounts (+9199999... / +9198765...). No data will be deleted. Proceed?',
          style: TextStyle(color: Color(0xFF9CA3AF)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Disable Accounts'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final count = await _repository.bulkDisableTestAccounts();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully soft-disabled $count test accounts.')),
        );
        _loadData();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to bulk disable test accounts: $e')),
        );
      }
    }
  }

  Future<void> _bulkDisableSelected() async {
    if (_selectedStaffIds.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Bulk Disable Selected Accounts', style: TextStyle(color: Colors.white)),
        content: Text(
          'This will soft-disable ${_selectedStaffIds.length} selected accounts. No data will be deleted. Proceed?',
          style: const TextStyle(color: Color(0xFF9CA3AF)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Disable Selected'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final why = await askAdminReason(context, title: 'Reason for disabling');
      if (why == null) return;
      try {
        int disabledCount = 0;
        for (final id in _selectedStaffIds) {
          await _repository.updateStaffStatus(id, false, reason: why);
          disabledCount++;
        }
        if (!mounted) return;
        setState(() => _selectedStaffIds.clear());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Soft-disabled $disabledCount accounts.')),
        );
        _loadData();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to bulk disable: ${adminErrorText(e)}')),
        );
      }
    }
  }

  Future<void> _quickForceLogout(String staffId, String staffName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Force Logout', style: TextStyle(color: Colors.white)),
        content: Text('Immediately terminate active sessions for $staffName?', style: const TextStyle(color: Color(0xFF9CA3AF))),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Force Logout'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final why = await askAdminReason(context, title: 'Reason for force logout');
      if (why == null) return;
      try {
        await _repository.forceLogoutStaff(staffId, reason: why);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sessions revoked for $staffName.')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to force logout: ${adminErrorText(e)}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSuperAdmin = _repository.currentAdminNotifier.value?.isSuperAdmin ?? false;

    final query = _searchQuery.trim().toLowerCase();
    final filtered = _staffList.where((s) {
      final name = (s['fullName']?.toString() ?? '').toLowerCase();
      final phone = (s['phone']?.toString() ?? '').toLowerCase();
      final email = (s['email']?.toString() ?? '').toLowerCase();
      final dept = (s['department']?.toString() ?? '').toLowerCase();
      final role = (s['role']?.toString() ?? '').toUpperCase();
      final isActive = s['isActive'] != false;

      final matchesQuery = query.isEmpty || name.contains(query) || phone.contains(query) || email.contains(query) || dept.contains(query);
      final matchesRole = _roleFilter == 'ALL' || role == _roleFilter;
      final matchesStatus = _statusFilter == 'ALL' || (_statusFilter == 'ACTIVE' && isActive) || (_statusFilter == 'DISABLED' && !isActive);
      final rawPhone = s['phone']?.toString() ?? '';
      final isTestAccount = s['isTestAccount'] == true || rawPhone.startsWith('+9199999') || ((rawPhone.startsWith('+9198765') || name.contains('ops admin')) && (name.contains('test') || name.contains('seed') || name.contains('admin')));
      return matchesQuery && matchesRole && matchesStatus && (!_hideTestAccounts || !isTestAccount);
    }).toList();

    return Column(
      children: [
        // Header & Actions
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Staff, Roles & Access Control', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text('Manage administrative staff, preset RBAC matrices, and per-user permission overrides.', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                      ],
                    ),
                  ),
                  if (isSuperAdmin) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FixKaroDesignSystem.errorRose,
                        side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onPressed: _bulkDisableTestAccounts,
                      icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                      label: const Text('Bulk Disable Tests'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD5B572),
                      foregroundColor: const Color(0xFF08080A),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onPressed: _openCreateStaffModal,
                    icon: const Icon(Icons.person_add_rounded, size: 18),
                    label: const Text('Provision New Staff'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TabBar(
                controller: _tabController,
                labelColor: const Color(0xFFD5B572),
                unselectedLabelColor: const Color(0xFF9CA3AF),
                indicatorColor: const Color(0xFFD5B572),
                tabs: const [
                  Tab(text: 'Staff Directory'),
                  Tab(text: 'Permission Matrix'),
                  Tab(text: 'Roles & Custom'),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1F2937)),

        // Body Tabs
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildDirectoryTab(filtered),
              _buildPermissionMatrixTab(),
              _buildRolesTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDirectoryTab(List<Map<String, dynamic>> filtered) {
    final totalItems = filtered.length;
    final totalPages = (totalItems / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _currentPage.clamp(1, totalPages);
    final startIndex = (currentPage - 1) * _pageSize;
    final pageItems = filtered.skip(startIndex).take(_pageSize).toList();

    return Column(
      children: [
        // Filter Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFF0D0E12),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search staff by name, phone, email...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (val) => setState(() {
                      _searchQuery = val;
                      _currentPage = 1;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _roleFilter,
                  dropdownColor: const Color(0xFF18191E),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Roles')),
                    DropdownMenuItem(value: 'SUPER_ADMIN', child: Text('SUPER_ADMIN')),
                    DropdownMenuItem(value: 'ADMIN', child: Text('ADMIN')),
                    DropdownMenuItem(value: 'FINANCE', child: Text('FINANCE')),
                    DropdownMenuItem(value: 'OPS', child: Text('OPS')),
                    DropdownMenuItem(value: 'SUPPORT', child: Text('SUPPORT')),
                    DropdownMenuItem(value: 'CONTENT', child: Text('CONTENT')),
                  ],
                  onChanged: (v) => setState(() {
                    _roleFilter = v ?? 'ALL';
                    _currentPage = 1;
                  }),
                ),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _statusFilter,
                  dropdownColor: const Color(0xFF18191E),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Status')),
                    DropdownMenuItem(value: 'ACTIVE', child: Text('Active Only')),
                    DropdownMenuItem(value: 'DISABLED', child: Text('Disabled Only')),
                  ],
                  onChanged: (v) => setState(() {
                    _statusFilter = v ?? 'ALL';
                    _currentPage = 1;
                  }),
                ),
                const SizedBox(width: 12),
                FilterChip(
                  label: const Text('Hide Test Accounts'),
                  selected: _hideTestAccounts,
                  onSelected: (v) => setState(() {
                    _hideTestAccounts = v;
                    _currentPage = 1;
                  }),
                  selectedColor: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                  checkmarkColor: const Color(0xFFF59E0B),
                ),
                const SizedBox(width: 10),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Reload Staff Directory',
                  onPressed: _loadData,
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),

        // Bulk Selection Bar
        if (_selectedStaffIds.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: const Color(0xFF1F2937),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    '${_selectedStaffIds.length} accounts selected',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(width: 16),
                  TextButton(
                    onPressed: () => setState(() => _selectedStaffIds.clear()),
                    child: const Text('Clear Selection'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.errorRose,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.block, size: 14),
                    label: const Text('Bulk Disable (Soft)'),
                    onPressed: _bulkDisableSelected,
                  ),
                ],
              ),
            ),
          ),

        // List / Error / Loading State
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
                          Text(_errorMessage!, style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Retry'),
                            onPressed: _loadData,
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Staff Accounts Found',
                            description: 'No staff accounts match your current search and role filters.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: pageItems.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (ctx, idx) {
                            final s = pageItems[idx];
                            final id = s['id']?.toString() ?? '';
                            final name = s['fullName']?.toString() ?? 'Staff Member';
                            final role = s['role']?.toString() ?? 'STAFF';
                            final roleDisplay = resolveRoleLabel(role, _rolesList);
                            final dept = s['department']?.toString() ?? 'Operations';
                            final phone = s['phone']?.toString() ?? '';
                            final email = s['email']?.toString() ?? '';
                            final isActive = s['isActive'] != false;
                            final perms = (s['permissions'] as List?)?.cast<String>() ?? [];
                            final isSuper = role == 'SUPER_ADMIN';
                            final isSelected = _selectedStaffIds.contains(id);

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: isSelected,
                                    activeColor: const Color(0xFFD5B572),
                                    checkColor: const Color(0xFF08080A),
                                    onChanged: (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedStaffIds.add(id);
                                        } else {
                                          _selectedStaffIds.remove(id);
                                        }
                                      });
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: isSuper
                                        ? const Color(0xFFD5B572).withValues(alpha: 0.3)
                                        : Colors.blue.withValues(alpha: 0.15),
                                    child: Text(
                                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'S',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isSuper ? const Color(0xFFD5B572) : Colors.blue.shade300,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                            FixKaroStatusBadge(
                                              label: roleDisplay,
                                              color: isSuper ? const Color(0xFFD5B572) : Colors.blue,
                                            ),
                                            FixKaroStatusBadge(
                                              label: isActive ? 'ACTIVE' : 'DISABLED',
                                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Dept: $dept • Phone: $phone • Email: ${email.isNotEmpty ? email : "N/A"}',
                                            style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                        const SizedBox(height: 6),
                                        Text(
                                          isSuper
                                              ? 'Full System Authority (*) across all 25 operational subsystems'
                                              : 'Active Permissions: ${perms.length} (${perms.isEmpty ? "None" : perms.take(4).join(", ")}${perms.length > 4 ? "..." : ""})',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFF4F4F5)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.logout_rounded, size: 18, color: FixKaroDesignSystem.errorRose),
                                    tooltip: 'Force Logout',
                                    onPressed: () => _quickForceLogout(id, name),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD5B572),
                                      foregroundColor: const Color(0xFF08080A),
                                    ),
                                    onPressed: () => _openStaffAccessSheet(id),
                                    icon: const Icon(Icons.security_rounded, size: 16),
                                    label: const Text('Manage Access'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),

        // Pagination Bar
        if (totalItems > _pageSize)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFF111827),
              border: Border(top: BorderSide(color: Color(0xFF1F2937))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Showing ${startIndex + 1}-${startIndex + pageItems.length} of $totalItems accounts',
                  style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: currentPage > 1 ? () => setState(() => _currentPage = currentPage - 1) : null,
                    ),
                    Text('Page $currentPage of $totalPages', style: const TextStyle(color: Colors.white, fontSize: 13)),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: currentPage < totalPages ? () => setState(() => _currentPage = currentPage + 1) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPermissionMatrixTab() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('FixKaro Granular System Permission Catalog', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text('Every operational API endpoint enforces mandatory module:action default-deny authorization.', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
        const SizedBox(height: 16),
        FixKaroSectionCard(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Module', style: TextStyle(fontWeight: FontWeight.bold))),
                DataColumn(label: Text('view')),
                DataColumn(label: Text('create')),
                DataColumn(label: Text('edit')),
                DataColumn(label: Text('delete')),
                DataColumn(label: Text('approve')),
                DataColumn(label: Text('export')),
                DataColumn(label: Text('reveal_pii')),
              ],
              rows: kRbacModules.map((m) {
                return DataRow(
                  cells: [
                    DataCell(Text(m.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    ...kRbacActions.map((a) {
                      return const DataCell(Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFFD5B572)));
                    }),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRolesTab() {
    final isSuperAdmin = _repository.currentAdminNotifier.value?.isSuperAdmin ?? false;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFF0D0E12),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Roles & Custom Permission Groups', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                    SizedBox(height: 2),
                    Text('System preset roles are protected. Custom roles can be created, cloned, and deactivated.', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              if (isSuperAdmin) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD5B572),
                    foregroundColor: const Color(0xFF08080A),
                  ),
                  onPressed: () => _openCreateRoleDialog(),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Role'),
                ),
                const SizedBox(width: 10),
              ],
              IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadRoles),
            ],
          ),
        ),
        Expanded(
          child: _rolesLoading
              ? const Center(child: CircularProgressIndicator())
              : _rolesError != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 40),
                          const SizedBox(height: 10),
                          Text(_rolesError!, style: const TextStyle(color: Color(0xFFEF4444))),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Retry'), onPressed: _loadRoles),
                        ],
                      ),
                    )
                  : _rolesList.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('No custom roles in the database yet.', style: TextStyle(color: Color(0xFF9CA3AF))),
                              const SizedBox(height: 8),
                              const Text('System preset roles (SUPER_ADMIN, ADMIN, FINANCE, OPS, SUPPORT, CONTENT, STAFF) are always available.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
                              const SizedBox(height: 16),
                              if (isSuperAdmin)
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                                  onPressed: _openCreateRoleDialog,
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: const Text('Create First Custom Role'),
                                ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: _rolesList.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (ctx, idx) {
                            final role = _rolesList[idx];
                            final name = role['name']?.toString() ?? 'Unknown';
                            final desc = role['description']?.toString() ?? '';
                            final userCount = (role['_count']?['adminUserRoles'] as int?) ?? 0;
                            final permCount = (role['rolePermissions'] as List?)?.length ?? 0;
                            final isSystem = kPresetRoles.contains(name.toUpperCase());

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: isSystem ? const Color(0xFFD5B572).withValues(alpha: 0.2) : Colors.purple.withValues(alpha: 0.15),
                                    child: Icon(
                                      isSystem ? Icons.shield_rounded : Icons.group_work_rounded,
                                      size: 18,
                                      color: isSystem ? const Color(0xFFD5B572) : Colors.purple.shade300,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
                                            const SizedBox(width: 8),
                                            if (isSystem)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFD5B572).withValues(alpha: 0.15),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text('SYSTEM', style: TextStyle(fontSize: 9, color: Color(0xFFD5B572), fontWeight: FontWeight.bold)),
                                              ),
                                          ],
                                        ),
                                        if (desc.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(desc, style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                        ],
                                        const SizedBox(height: 4),
                                        Text(
                                          '$userCount assigned • $permCount permission codes',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!isSystem && isSuperAdmin) ...[
                                    IconButton(
                                      icon: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF9CA3AF)),
                                      tooltip: 'Clone Role',
                                      onPressed: () => _cloneRole(role),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit_rounded, size: 18, color: Color(0xFF9CA3AF)),
                                      tooltip: 'Edit Role',
                                      onPressed: () => _editRole(role),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFEF4444)),
                                      tooltip: 'Delete Role (only if no assigned users)',
                                      onPressed: userCount > 0 ? null : () => _deleteRole(role),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  void _openCreateRoleDialog({Map<String, dynamic>? cloneFrom}) {
    showDialog(
      context: context,
      builder: (_) => _RoleFormDialog(
        existingRole: null,
        cloneFrom: cloneFrom,
        onSaved: _loadRoles,
      ),
    );
  }

  void _editRole(Map<String, dynamic> role) {
    showDialog(
      context: context,
      builder: (_) => _RoleFormDialog(
        existingRole: role,
        onSaved: _loadRoles,
      ),
    );
  }

  void _cloneRole(Map<String, dynamic> role) {
    final cloneData = {
      ...role,
      'name': '${role['name']}_COPY',
      'id': null,
    };
    _openCreateRoleDialog(cloneFrom: cloneData);
  }

  Future<void> _deleteRole(Map<String, dynamic> role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Delete Custom Role', style: TextStyle(color: Colors.white)),
        content: Text('Delete role "${role['name']}"? This cannot be undone.', style: const TextStyle(color: Color(0xFF9CA3AF))),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await _repository.deleteAdminRole(role['id'] as String);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Role deleted.')));
        _loadRoles();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete role: $e')));
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ROLE FORM DIALOG (Create / Clone / Edit)
// ─────────────────────────────────────────────────────────────────────────────
class _RoleFormDialog extends StatefulWidget {
  const _RoleFormDialog({
    this.existingRole,
    this.cloneFrom,
    required this.onSaved,
  });

  final Map<String, dynamic>? existingRole;
  final Map<String, dynamic>? cloneFrom;
  final VoidCallback onSaved;

  @override
  State<_RoleFormDialog> createState() => _RoleFormDialogState();
}

class _RoleFormDialogState extends State<_RoleFormDialog> {
  final AdminRepository _repository = AdminRepository.instance;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  Set<String> _selectedPerms = {};
  bool _isSaving = false;
  String? _backendError;

  bool get _isEdit => widget.existingRole != null;

  @override
  void initState() {
    super.initState();
    final src = widget.existingRole ?? widget.cloneFrom;
    _nameCtrl = TextEditingController(text: src?['name']?.toString() ?? '');
    _descCtrl = TextEditingController(text: src?['description']?.toString() ?? '');
    final perms = (src?['rolePermissions'] as List?) ?? [];
    _selectedPerms = perms.map((p) => p['permission']?['code']?.toString() ?? p['code']?.toString() ?? '').where((s) => s.isNotEmpty).toSet();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _isSaving = true; _backendError = null; });
    try {
      if (_isEdit) {
        await _repository.updateAdminRole(
          widget.existingRole!['id'] as String,
          description: _descCtrl.text.trim(),
          permissionCodes: _selectedPerms.toList(),
        );
      } else {
        await _repository.createAdminRole(
          name: _nameCtrl.text.trim().toUpperCase(),
          description: _descCtrl.text.trim(),
          permissionCodes: _selectedPerms.toList(),
        );
      }
      if (!mounted) return;
      // Creating a role keeps its name and description only; editing keeps the permissions too
      if (!_isEdit && _selectedPerms.isNotEmpty) {
        showAdminSaved(ScaffoldMessenger.of(context), notKept: ['the permissions']);
      }
      widget.onSaved();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _backendError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF18191E),
      title: Text(_isEdit ? 'Edit Role' : (widget.cloneFrom != null ? 'Clone Role' : 'Create Custom Role'),
          style: const TextStyle(color: Colors.white)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_backendError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFEF4444)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_backendError!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12))),
                    ],
                  ),
                ),
              ],
              TextFormField(
                controller: _nameCtrl,
                enabled: !_isEdit,
                decoration: const InputDecoration(labelText: 'Role Name *', hintText: 'e.g. CONTENT_LEAD', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Name required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              const Text('Quick Preset (optional)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: kPresetRoles.map((r) => ActionChip(
                  label: Text(r, style: const TextStyle(fontSize: 11)),
                  onPressed: () => setState(() => _selectedPerms = computePresetPermissions(r)),
                )).toList(),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Module Permissions (${_selectedPerms.length} selected)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(() {
                          for (final m in kRbacModules) {
                            for (final a in kRbacActions) { _selectedPerms.add('$m:$a'); }
                          }
                        }),
                        child: const Text('All', style: TextStyle(fontSize: 11)),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _selectedPerms.clear()),
                        child: const Text('Clear', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(
                width: 460,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final m in kRbacModules)
                      for (final a in kRbacActions)
                        FilterChip(
                          label: Text('$m:$a', style: const TextStyle(fontSize: 10)),
                          selected: _selectedPerms.contains('$m:$a'),
                          onSelected: (v) => setState(() {
                            if (v) { _selectedPerms.add('$m:$a'); } else { _selectedPerms.remove('$m:$a'); }
                          }),
                          selectedColor: const Color(0xFFD5B572).withValues(alpha: 0.2),
                          checkmarkColor: const Color(0xFFD5B572),
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_isEdit ? 'Save Changes' : 'Create Role'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROVISION / CREATE STAFF DIALOG
// ─────────────────────────────────────────────────────────────────────────────
class CreateStaffDialog extends StatefulWidget {
  const CreateStaffDialog({super.key, required this.onStaffCreated});

  final VoidCallback onStaffCreated;

  @override
  State<CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<CreateStaffDialog> {
  final AdminRepository _repository = AdminRepository.instance;
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _deptController = TextEditingController(text: 'Operations');

  String _selectedRole = 'OPS';
  bool _isSubmitting = false;
  String? _backendError;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _deptController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _backendError = null;
    });

    try {
      await _repository.createStaffMember(
        fullName: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        email: _emailController.text.trim(),
        role: _selectedRole,
        department: _deptController.text.trim(),
        reason: 'Administrative provisioning of $_selectedRole account',
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff account provisioned successfully.')),
      );
      widget.onStaffCreated();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _backendError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCurrentSuperAdmin = _repository.currentAdminNotifier.value?.isSuperAdmin ?? false;

    return AlertDialog(
      backgroundColor: const Color(0xFF18191E),
      title: const Text('Provision New Staff Account', style: TextStyle(color: Colors.white)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_backendError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: FixKaroDesignSystem.errorRose),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_backendError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ],
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder()),
                validator: (val) => (val == null || val.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number *',
                  hintText: '+919876543210',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Phone number is required';
                  final clean = val.trim().replaceAll(RegExp(r'[\s-]'), '');
                  if (!clean.startsWith('+91') && clean.length != 10) {
                    return 'Enter 10-digit Indian mobile number (+91XXXXXXXXXX)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                validator: (val) {
                  if (val != null && val.trim().isNotEmpty && !val.contains('@')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _deptController,
                decoration: const InputDecoration(labelText: 'Department', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                dropdownColor: const Color(0xFF18191E),
                decoration: const InputDecoration(labelText: 'Operational Role *', border: OutlineInputBorder()),
                items: buildRoleDropdownItems(_selectedRole, includeSuperAdmin: isCurrentSuperAdmin),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedRole = val);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Provision Account'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MANAGE ACCESS DIALOG & GRANULAR PERMISSION MATRIX SHEET
// ─────────────────────────────────────────────────────────────────────────────
class StaffAccessControlSheet extends StatefulWidget {
  const StaffAccessControlSheet({
    super.key,
    required this.staffId,
    required this.onChanged,
    this.initialStaffDetail,
  });

  final String staffId;
  final VoidCallback onChanged;
  final Map<String, dynamic>? initialStaffDetail;

  @override
  State<StaffAccessControlSheet> createState() => _StaffAccessControlSheetState();
}

class _StaffAccessControlSheetState extends State<StaffAccessControlSheet> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _reasonController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  String? _saveError;
  Map<String, dynamic>? _staffDetail;
  Set<String> _selectedPermissions = {};
  String _selectedRole = 'OPS';

  @override
  void initState() {
    super.initState();
    if (widget.initialStaffDetail != null) {
      final detail = widget.initialStaffDetail!;
      final perms = (detail['permissions'] as List?)?.cast<String>() ?? [];
      final role = normaliseRole(detail['role']?.toString());
      _isLoading = false;
      _staffDetail = detail;
      _selectedPermissions = Set.from(perms);
      _selectedRole = role;
    } else {
      _loadDetail();
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _saveError = null;
    });

    try {
      final detail = await _repository.fetchStaffDetail(widget.staffId);
      if (!mounted) return;

      if (detail != null) {
        final perms = (detail['permissions'] as List?)?.cast<String>() ?? [];
        // normaliseRole maps STAFFROLE_*/STAFF/etc. to a valid preset or keeps custom value
        final role = normaliseRole(detail['role']?.toString());
        setState(() {
          _isLoading = false;
          _staffDetail = detail;
          _selectedPermissions = Set.from(perms);
          _selectedRole = role;
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Staff account not found.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _applyPreset(String presetRole) {
    setState(() {
      _selectedRole = presetRole;
      _selectedPermissions = computePresetPermissions(presetRole);
    });
  }

  Future<void> _savePermissions() async {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _saveError = 'A mandatory justification reason is required before saving permissions.');
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      await _repository.updateStaffPermissions(
        widget.staffId,
        role: _selectedRole,
        permissions: _selectedPermissions.toList(),
        reason: reason,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);
      // The permissions route does not read the reason
      showAdminSaved(ScaffoldMessenger.of(context), notKept: ['the reason']);
      widget.onChanged();
      _loadDetail();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _toggleStatus(bool targetActive) async {
    final actionLabel = targetActive ? 'Enable' : 'Disable';
    final reasonCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: Text('$actionLabel Staff Account', style: const TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Are you sure you want to $actionLabel this staff account?', style: const TextStyle(color: Color(0xFF9CA3AF))),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Justification Reason *', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: targetActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: Text('$actionLabel Account'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _repository.updateStaffStatus(
          widget.staffId,
          targetActive,
          reason: reasonCtrl.text.trim(),
        );

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Staff account ${targetActive ? "enabled" : "disabled"} successfully.')),
        );
        widget.onChanged();
        _loadDetail();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: ${adminErrorText(e)}')),
        );
      }
    }
  }

  Future<void> _forceLogout() async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Force Logout & Revoke Sessions', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This will immediately terminate all active sessions for this staff member. Proceed?', style: TextStyle(color: Color(0xFF9CA3AF))),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason for revocation *', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Revoke Sessions'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _repository.forceLogoutStaff(widget.staffId, reason: reasonCtrl.text.trim());
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All active sessions revoked successfully.')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to revoke sessions: ${adminErrorText(e)}')),
        );
      }
    }
  }

  Future<void> _viewLoginHistory() async {
    final history = await _repository.fetchStaffLoginHistory(widget.staffId);
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18191E),
        title: const Text('Login History', style: TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 500,
          height: 350,
          child: history.isEmpty
              ? const Center(child: Text('No login history records found.', style: TextStyle(color: Color(0xFF9CA3AF))))
              : ListView.separated(
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const Divider(color: Color(0xFF1F2937)),
                  itemBuilder: (c, idx) {
                    final item = history[idx];
                    final success = item['success'] == true;
                    final ip = item['ipAddress'] ?? '127.0.0.1';
                    final date = item['createdAt'] ?? '';
                    final reason = item['failReason'] ?? (success ? 'Success' : 'Failed');
                    return ListTile(
                      dense: true,
                      leading: Icon(success ? Icons.check_circle : Icons.cancel, color: success ? Colors.green : Colors.red, size: 18),
                      title: Text('$ip • $reason', style: const TextStyle(color: Colors.white, fontSize: 13)),
                      subtitle: Text(date, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Color(0xFF18191E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 48),
                        const SizedBox(height: 12),
                        Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 14)),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Retry'),
                          onPressed: _loadDetail,
                        ),
                      ],
                    ),
                  ),
                )
              : _buildSheetBody(),
    );
  }

  Widget _buildSheetBody() {
    final name = _staffDetail?['fullName']?.toString() ?? 'Staff';
    final phone = _staffDetail?['phone']?.toString() ?? '';
    final dept = _staffDetail?['department']?.toString() ?? '';
    final isActive = _staffDetail?['isActive'] != false;
    final isCurrentSuperAdmin = _repository.currentAdminNotifier.value?.isSuperAdmin ?? false;

    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(0xFFD5B572).withValues(alpha: 0.25),
                child: Text(name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'S',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFD5B572))),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(name,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            overflow: TextOverflow.ellipsis),
                        FixKaroStatusBadge(label: _selectedRole, color: _selectedRole == 'SUPER_ADMIN' ? const Color(0xFFD5B572) : Colors.blue),
                        FixKaroStatusBadge(
                          label: isActive ? 'ACTIVE' : 'DISABLED',
                          color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('Dept: $dept • Phone: $phone', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            textStyle: const TextStyle(fontSize: 12),
                          ),
                          icon: const Icon(Icons.history_rounded, size: 14),
                          label: const Text('Login History'),
                          onPressed: _viewLoginHistory,
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.errorRose,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            textStyle: const TextStyle(fontSize: 12),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 14),
                          label: const Text('Force Logout'),
                          onPressed: _forceLogout,
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            textStyle: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () => _toggleStatus(!isActive),
                          icon: Icon(isActive ? Icons.block : Icons.check_circle, size: 14),
                          label: Text(isActive ? 'Disable' : 'Enable'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
            ],
          ),
        ),

        // Scrollable Body
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_saveError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: FixKaroDesignSystem.errorRose),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(_saveError!, style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ],

                // Role Dropdown & Preset Buttons
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 250,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Base Role Preset', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedRole,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF18191E),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                            items: buildRoleDropdownItems(_selectedRole, includeSuperAdmin: isCurrentSuperAdmin),
                            onChanged: (val) {
                              if (val != null) _applyPreset(val);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Quick Role Presets', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: kPresetRoles.map((r) {
                              if (r == 'SUPER_ADMIN' && !isCurrentSuperAdmin) return const SizedBox.shrink();
                              final isSelected = _selectedRole == r;
                              return ChoiceChip(
                                label: Text(r),
                                selected: isSelected,
                                selectedColor: const Color(0xFFD5B572).withValues(alpha: 0.3),
                                onSelected: (_) => _applyPreset(r),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Matrix Section
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Granular Operational Permission Matrix', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text('Rows = Modules (25), Columns = Actions (7). Selected: ${_selectedPermissions.length} permissions.',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () {
                            setState(() {
                              for (final m in kRbacModules) {
                                for (final a in kRbacActions) {
                                  _selectedPermissions.add('$m:$a');
                                }
                              }
                            });
                          },
                          child: const Text('Select All'),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _selectedPermissions.clear()),
                          child: const Text('Clear All'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                FixKaroSectionCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Sticky First Column (Module Name)
                      SizedBox(
                        width: 140,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 48,
                              alignment: Alignment.centerLeft,
                              decoration: const BoxDecoration(
                                color: Color(0xFF111827),
                                border: Border(bottom: BorderSide(color: Color(0xFF374151))),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: const Text('MODULE', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 12)),
                            ),
                            ...kRbacModules.map((m) => Container(
                                  height: 48,
                                  alignment: Alignment.centerLeft,
                                  decoration: const BoxDecoration(
                                    border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(m.toUpperCase(),
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white),
                                      overflow: TextOverflow.ellipsis),
                                )),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      // Horizontally Scrollable Action Columns (including REVEAL PII)
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 48,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF111827),
                                  border: Border(bottom: BorderSide(color: Color(0xFF374151))),
                                ),
                                child: Row(
                                  children: kRbacActions.map((a) => Container(
                                        width: a == 'reveal_pii' ? 110 : 80,
                                        alignment: Alignment.center,
                                        child: Text(
                                          a == 'reveal_pii' ? 'REVEAL PII' : a.toUpperCase(),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFFD5B572)),
                                        ),
                                      )).toList(),
                                ),
                              ),
                              ...kRbacModules.map((m) => Container(
                                    height: 48,
                                    decoration: const BoxDecoration(
                                      border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
                                    ),
                                    child: Row(
                                      children: kRbacActions.map((a) {
                                        final code = '$m:$a';
                                        final isChecked = _selectedPermissions.contains('*') || _selectedPermissions.contains(code);
                                        return Container(
                                          width: a == 'reveal_pii' ? 110 : 80,
                                          alignment: Alignment.center,
                                          child: Checkbox(
                                            value: isChecked,
                                            activeColor: const Color(0xFFD5B572),
                                            checkColor: const Color(0xFF08080A),
                                            onChanged: (val) {
                                              setState(() {
                                                if (val == true) {
                                                  _selectedPermissions.add(code);
                                                } else {
                                                  _selectedPermissions.remove(code);
                                                  _selectedPermissions.remove('*');
                                                }
                                              });
                                            },
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Mandatory Justification Reason
                const Text('Justification Reason (Mandatory for Audit Trail) *', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 6),
                TextField(
                  controller: _reasonController,
                  decoration: InputDecoration(
                    hintText: 'e.g. Assigned Finance role for quarterly reconciliation duties...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    errorText: _saveError != null && _reasonController.text.trim().isEmpty ? 'Reason is required' : null,
                  ),
                ),
                const SizedBox(height: 20),

                // Save Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD5B572),
                    foregroundColor: const Color(0xFF08080A),
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _isSaving ? null : _savePermissions,
                  icon: _isSaving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded),
                  label: Text(_isSaving ? 'Auditing & Saving Permissions...' : 'Save Role & Permission Changes',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
