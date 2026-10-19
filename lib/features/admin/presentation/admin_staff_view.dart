import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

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
  Map<String, dynamic>? _catalogData;
  String _searchQuery = '';
  String _roleFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final staff = await _repository.fetchStaffMembers();
      final catalog = await _repository.fetchSystemPermissionsCatalog();

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _staffList = staff;
        _catalogData = catalog;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load staff accounts & permission catalog.';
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

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _staffList.where((s) {
      final name = (s['fullName']?.toString() ?? '').toLowerCase();
      final phone = (s['phone']?.toString() ?? '').toLowerCase();
      final email = (s['email']?.toString() ?? '').toLowerCase();
      final dept = (s['department']?.toString() ?? '').toLowerCase();
      final role = (s['role']?.toString() ?? '').toUpperCase();

      final matchesQuery = query.isEmpty || name.contains(query) || phone.contains(query) || email.contains(query) || dept.contains(query);
      final matchesRole = _roleFilter == 'ALL' || role == _roleFilter;
      return matchesQuery && matchesRole;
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
                        const Text('Staff & Permissions Center', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text('Manage ${_staffList.length} administrative & operational staff accounts.', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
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
                  Tab(text: 'Granular Permission Matrix'),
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
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDirectoryTab(List<Map<String, dynamic>> filtered) {
    return Column(
      children: [
        // Filter Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFF0D0E12),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search staff by name, phone, email, or department...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 12),
              ChoiceChip(
                label: const Text('All Roles'),
                selected: _roleFilter == 'ALL',
                onSelected: (_) => setState(() => _roleFilter = 'ALL'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Admins Only'),
                selected: _roleFilter == 'ADMIN',
                onSelected: (_) => setState(() => _roleFilter = 'ADMIN'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Staff Only'),
                selected: _roleFilter == 'STAFF',
                onSelected: (_) => setState(() => _roleFilter = 'STAFF'),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loadData,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // List
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(child: Text(_errorMessage!))
                  : filtered.isEmpty
                      ? const Center(child: FixKaroEmptyState(title: 'No Staff Accounts Found', description: 'No staff accounts match your current query.'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (ctx, idx) {
                            final s = filtered[idx];
                            final id = s['id']?.toString() ?? '';
                            final name = s['fullName']?.toString() ?? 'Staff Member';
                            final role = s['role']?.toString() ?? 'STAFF';
                            final dept = s['department']?.toString() ?? 'Operations';
                            final phone = s['phone']?.toString() ?? '';
                            final email = s['email']?.toString() ?? '';
                            final isActive = s['isActive'] != false;
                            final perms = (s['permissions'] as List?)?.cast<String>() ?? [];

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: role == 'ADMIN'
                                        ? FixKaroTheme.softFawn.withValues(alpha: 0.25)
                                        : Colors.blue.withValues(alpha: 0.15),
                                    child: Text(
                                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'S',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: role == 'ADMIN' ? FixKaroTheme.carbonBlack : Colors.blue.shade800,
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
                                            Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                            const SizedBox(width: 10),
                                            FixKaroStatusBadge(
                                              label: role,
                                              color: role == 'ADMIN' ? FixKaroTheme.softFawn : Colors.blue,
                                            ),
                                            const SizedBox(width: 6),
                                            FixKaroStatusBadge(
                                              label: isActive ? 'ACTIVE' : 'DISABLED',
                                              color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Dept: $dept • Phone: $phone • Email: ${email.isNotEmpty ? email : 'N/A'}',
                                            style: const TextStyle(fontSize: 12, color: const Color(0xFF9CA3AF))),
                                        const SizedBox(height: 6),
                                        Text(
                                          role == 'ADMIN'
                                              ? 'Full Administrative Privilege (12 / 12 System Permissions)'
                                              : 'Granted Permissions: ${perms.length} active (${perms.isEmpty ? 'None' : perms.take(3).join(', ')}${perms.length > 3 ? '...' : ''})',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFFF4F4F5)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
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
      ],
    );
  }

  Widget _buildPermissionMatrixTab() {
    final perms = ((_catalogData?['permissions'] as List?) ?? []).cast<Map<String, dynamic>>();
    if (perms.isEmpty) {
      return const Center(child: Text('Loading system permission matrix catalog...'));
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('FixKaro Granular System Permission Catalog', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text('Every operational API endpoint enforces mandatory role or granular permission authorization.', style: TextStyle(fontSize: 12, color: const Color(0xFF9CA3AF))),
        const SizedBox(height: 16),
        FixKaroSectionCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: perms.map((p) {
              final code = p['code']?.toString() ?? '';
              final label = p['label']?.toString() ?? '';
              final category = p['category']?.toString() ?? 'General';

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(category.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFFF4F4F5))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          Text('Code: $code', style: const TextStyle(fontSize: 11, color: const Color(0xFF9CA3AF))),
                        ],
                      ),
                    ),
                    const FixKaroStatusBadge(label: 'ADMIN: YES', color: FixKaroDesignSystem.successGreen),
                    const SizedBox(width: 8),
                    const FixKaroStatusBadge(label: 'STAFF: CUSTOM', color: FixKaroTheme.softFawn),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROVISION STAFF DIALOG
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

  String _selectedRole = 'STAFF';
  bool _isSubmitting = false;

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

    setState(() => _isSubmitting = true);

    final success = await _repository.createStaffMember(
      fullName: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
      role: _selectedRole,
      department: _deptController.text.trim(),
      permissions: _selectedRole == 'STAFF' ? ['bookings:view', 'customers:view', 'workers:view'] : null,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff account provisioned successfully.')),
      );
      widget.onStaffCreated();
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to provision staff account. Check mobile number format.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Provision New Staff Account'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder()),
                validator: (val) => (val == null || val.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: 'Mobile Number *', hintText: '+919876543210', border: OutlineInputBorder()),
                validator: (val) => (val == null || val.trim().isEmpty) ? 'Phone number is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _deptController,
                decoration: const InputDecoration(labelText: 'Department', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                decoration: const InputDecoration(labelText: 'Operational Role', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'STAFF', child: Text('STAFF (Custom Granular Permissions)')),
                  DropdownMenuItem(value: 'ADMIN', child: Text('ADMIN (Super Administrative Privilege)')),
                ],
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
// STAFF ACCESS CONTROL & PERMISSIONS SHEET
// ─────────────────────────────────────────────────────────────────────────────
class StaffAccessControlSheet extends StatefulWidget {
  const StaffAccessControlSheet({
    super.key,
    required this.staffId,
    required this.onChanged,
  });

  final String staffId;
  final VoidCallback onChanged;

  @override
  State<StaffAccessControlSheet> createState() => _StaffAccessControlSheetState();
}

class _StaffAccessControlSheetState extends State<StaffAccessControlSheet> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _staffDetail;
  Map<String, dynamic>? _catalog;
  Set<String> _selectedPermissions = {};
  String _selectedRole = 'STAFF';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final detail = await _repository.fetchStaffDetail(widget.staffId);
    final catalog = await _repository.fetchSystemPermissionsCatalog();

    if (!mounted) return;

    if (detail != null) {
      final perms = (detail['permissions'] as List?)?.cast<String>() ?? [];
      final role = detail['role']?.toString() ?? 'STAFF';

      setState(() {
        _isLoading = false;
        _staffDetail = detail;
        _catalog = catalog;
        _selectedPermissions = Set.from(perms);
        _selectedRole = role;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load staff detail.';
      });
    }
  }

  Future<void> _savePermissions() async {
    final success = await _repository.updateStaffPermissions(
      widget.staffId,
      role: _selectedRole,
      permissions: _selectedPermissions.toList(),
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Staff role & granular permissions updated successfully.')),
      );
      widget.onChanged();
      _loadDetail();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update staff permissions. Check Super Admin self-demotion rules.')),
      );
    }
  }

  Future<void> _toggleStatus(bool targetActive) async {
    final actionLabel = targetActive ? 'Enable' : 'Disable';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$actionLabel Staff Account'),
        content: Text('Are you sure you want to $actionLabel this staff account?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: targetActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('$actionLabel Account'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.updateStaffStatus(
        widget.staffId,
        targetActive,
        reason: 'Admin operational action',
      );

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Staff account ${targetActive ? "enabled" : "disabled"} successfully.')),
        );
        widget.onChanged();
        _loadDetail();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update staff status. Check Last-Admin protection guard.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Color(0xFF18191E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!))
              : _buildSheetBody(),
    );
  }

  Widget _buildSheetBody() {
    final name = _staffDetail?['fullName']?.toString() ?? 'Staff';
    final phone = _staffDetail?['phone']?.toString() ?? '';
    final dept = _staffDetail?['department']?.toString() ?? '';
    final isActive = _staffDetail?['isActive'] != false;
    final allPerms = ((_catalog?['permissions'] as List?) ?? []).cast<Map<String, dynamic>>();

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
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                child: Text(name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'S',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: const Color(0xFFF4F4F5))),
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
                        FixKaroStatusBadge(label: _selectedRole, color: _selectedRole == 'ADMIN' ? FixKaroTheme.softFawn : Colors.blue),
                        const SizedBox(width: 6),
                        FixKaroStatusBadge(
                          label: isActive ? 'ACTIVE' : 'DISABLED',
                          color: isActive ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                        ),
                      ],
                    ),
                    Text('Dept: $dept • Phone: $phone', style: const TextStyle(fontSize: 12, color: const Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isActive ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _toggleStatus(!isActive),
                icon: Icon(isActive ? Icons.block : Icons.check_circle, size: 16),
                label: Text(isActive ? 'Disable Account' : 'Enable Account'),
              ),
              const SizedBox(width: 8),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
            ],
          ),
        ),

        // Body Scroll
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Role Selector
                const Text('Role Authorization', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('STAFF (Custom Granular Permissions)'),
                      selected: _selectedRole == 'STAFF',
                      onSelected: (selected) {
                        if (selected) setState(() => _selectedRole = 'STAFF');
                      },
                    ),
                    const SizedBox(width: 12),
                    ChoiceChip(
                      label: const Text('ADMIN (Full Super Admin Privilege)'),
                      selected: _selectedRole == 'ADMIN',
                      onSelected: (selected) {
                        if (selected) setState(() => _selectedRole = 'ADMIN');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Permissions List
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Granular Operational Permissions Matrix', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    if (_selectedRole == 'STAFF')
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (_selectedPermissions.length == allPerms.length) {
                              _selectedPermissions.clear();
                            } else {
                              _selectedPermissions = Set.from(allPerms.map((p) => p['code']?.toString() ?? ''));
                            }
                          });
                        },
                        child: Text(_selectedPermissions.length == allPerms.length ? 'Deselect All' : 'Select All'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_selectedRole == 'ADMIN')
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.shield_rounded, color: FixKaroDesignSystem.successGreen),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Super Admin accounts possess full system authority across all 12 operational subsystems by default.',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.successGreen),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: allPerms.map((p) {
                        final code = p['code']?.toString() ?? '';
                        final label = p['label']?.toString() ?? '';
                        final category = p['category']?.toString() ?? '';
                        final isChecked = _selectedPermissions.contains(code);

                        return CheckboxListTile(
                          value: isChecked,
                          title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          subtitle: Text('[$category] Code: $code', style: const TextStyle(fontSize: 11, color: const Color(0xFF9CA3AF))),
                          activeColor: FixKaroTheme.carbonBlack,
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _selectedPermissions.add(code);
                              } else {
                                _selectedPermissions.remove(code);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),

                const SizedBox(height: 24),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _savePermissions,
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Role & Permissions Provisioning', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
