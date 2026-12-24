import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'widgets/admin_pager.dart';
import 'admin_user_sessions_dialog.dart';

class AdminWorkersView extends StatefulWidget {
  const AdminWorkersView({
    super.key,
    this.initialWorkers,
  });

  final List<Map<String, dynamic>>? initialWorkers;

  @override
  State<AdminWorkersView> createState() => _AdminWorkersViewState();
}

class _AdminWorkersViewState extends State<AdminWorkersView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _allWorkers = [];
  String _searchQuery = '';
  String? _statusFilter;
  bool _hideTestWorkers = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialWorkers != null) {
      _allWorkers = widget.initialWorkers!;
      _isLoading = false;
    } else {
      _loadWorkers();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _page = 1;

  Future<void> _loadWorkers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchWorkers(page: _page);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _allWorkers = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load technician directory.';
        });
      }
    }
  }

  Future<void> _showWorkerDetailModal(String workerId) async {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 550,
          child: FutureBuilder<Map<String, dynamic>?>(
            future: _repository.fetchWorkerDetail(workerId),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(height: 250, child: Center(child: CircularProgressIndicator()));
              }

              final worker = snapshot.data ?? {};
              final name = worker['fullName']?.toString() ?? 'Partner';
              final phone = worker['phone']?.toString() ?? 'Protected';
              final status = worker['verificationStatus']?.toString() ?? 'PENDING';
              final isOnline = worker['isOnline'] == true;
              final rating = (worker['ratingAvg'] as num?)?.toStringAsFixed(1) ?? '5.0';
              final totalJobs = (worker['totalJobs'] as num?) ?? 0;
              final serviceAreas = worker['serviceAreas'] as List<dynamic>? ?? [];

              Color statusColor = FixKaroTheme.softFawn;
              if (status == 'VERIFIED') statusColor = FixKaroDesignSystem.successGreen;
              if (status == 'SUSPENDED') statusColor = FixKaroDesignSystem.errorRose;

              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                          child: Text(
                            name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'W',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFFF4F4F5)),
                          ),
                        ),
                        const SizedBox(width: 16),
                        IconButton(
                          key: const Key('admin_worker_sessions_btn'),
                          tooltip: 'Sessions and devices',
                          onPressed: () => AdminUserSessionsDialog.show(context, kind: 'workers', id: workerId),
                          icon: const Icon(Icons.devices_rounded),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  FixKaroStatusBadge(label: status, color: statusColor),
                                  const SizedBox(width: 8),
                                  Text(isOnline ? '🟢 ONLINE' : '⚪ OFFLINE', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    const Text('Partner Operational Metadata', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Partner ID: $workerId', style: const TextStyle(fontSize: 12)),
                          const SizedBox(height: 4),
                          Text('Phone Contact: $phone', style: const TextStyle(fontSize: 12)),
                          const SizedBox(height: 4),
                          Text('Rating: ⭐ $rating • Completed Jobs: $totalJobs', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text('Assigned Service Areas & PIN Codes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    if (serviceAreas.isEmpty)
                      const Text('Default City Operations Coverage', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12))
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: serviceAreas.map((sa) {
                          final pincode = sa['pincode']?.toString() ?? '';
                          return Chip(
                            label: Text('PIN $pincode'),
                            backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 20),
                    const Text('KYC Approval & Compliance Action', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (status != 'VERIFIED')
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.successGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.verified_rounded, size: 16),
                            label: const Text('Approve (VERIFIED)'),
                            onPressed: () async {
                              final ok = await _repository.updateWorkerVerification(workerId, 'VERIFIED');
                              if (ok && ctx.mounted) {
                                Navigator.of(ctx).pop();
                                _loadWorkers();
                              }
                            },
                          ),
                        if (status != 'REJECTED')
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: FixKaroDesignSystem.errorRose,
                              side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.cancel_outlined, size: 16),
                            label: const Text('Reject (REJECTED)'),
                            onPressed: () async {
                              final ok = await _repository.updateWorkerVerification(workerId, 'REJECTED');
                              if (ok && ctx.mounted) {
                                Navigator.of(ctx).pop();
                                _loadWorkers();
                              }
                            },
                          ),
                        if (status != 'SUSPENDED')
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: FixKaroTheme.carbonBlack,
                              side: const BorderSide(color: Color(0xFFF4F4F5)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.pause_circle_outline_rounded, size: 16),
                            label: const Text('Suspend (SUSPENDED)'),
                            onPressed: () async {
                              final ok = await _repository.updateWorkerVerification(workerId, 'SUSPENDED');
                              if (ok && ctx.mounted) {
                                Navigator.of(ctx).pop();
                                _loadWorkers();
                              }
                            },
                          ),
                        if (status != 'PENDING')
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: FixKaroTheme.mutedText,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Reset (PENDING)'),
                            onPressed: () async {
                              final ok = await _repository.updateWorkerVerification(workerId, 'PENDING');
                              if (ok && ctx.mounted) {
                                Navigator.of(ctx).pop();
                                _loadWorkers();
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close Profile'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _handleAccountAction(String workerId, String action, String name) async {
    String? reason;
    if (action == 'SUSPEND') {
      reason = await _showSuspendReasonDialog(context, name);
      if (reason == null || reason.trim().isEmpty) return;
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'SUSPEND' ? 'Suspend Account' : 'Reactivate Account'),
        content: Text('Are you sure you want to $action $name?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: action == 'SUSPEND' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await _repository.updateWorkerAccountStatus(
      workerId,
      action: action,
      reason: reason,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Worker $name has been ${action == 'SUSPEND' ? 'suspended' : 'reactivated'}.'),
          backgroundColor: action == 'SUSPEND' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
        ),
      );
      _loadWorkers();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update worker status. Please retry.')),
      );
    }
  }

  Future<String?> _showSuspendReasonDialog(BuildContext context, String name) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Suspension Reason for $name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter compliance or administrative justification:'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: 'e.g., Quality violation, Customer complaint dispute, Fraud investigation',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(controller.text.trim());
              }
            },
            child: const Text('Confirm Suspension'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _allWorkers.where((w) {
      final matchesStatus = _statusFilter == null || w['verificationStatus'] == _statusFilter;
      final name = (w['fullName']?.toString() ?? '').toLowerCase();
      final id = (w['id']?.toString() ?? '').toLowerCase();
      final phone = (w['phone']?.toString() ?? '');
      final isTest = name.contains('test') || phone.contains('99999') || phone.contains('00000');
      final matchesQuery = query.isEmpty || name.contains(query) || id.contains(query);
      return matchesStatus && matchesQuery && (!_hideTestWorkers || !isTest);
    }).toList();

    return Column(
      children: [
        // Editorial Page Header
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 12),
          child: AdminEditorialHeader(
            eyebrow: 'FIXKARO / WORKFORCE',
            title: 'Worker Performance & Quality Center',
            subtitle: 'Monitor technician completion rates, safety risk indicators, and operational availability',
            statusBadgeText: 'LIVE DISPATCH',
            action: IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AdminEditorialTheme.textPrimary),
              tooltip: 'Refresh Directory',
              onPressed: _loadWorkers,
            ),
          ),
        ),

        // Search & Filter Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          color: AdminEditorialTheme.background,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final chips = SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _statusFilter == null,
                      selectedColor: AdminEditorialTheme.accentGold,
                      backgroundColor: AdminEditorialTheme.surface,
                      labelStyle: TextStyle(
                        color: _statusFilter == null ? Colors.black : AdminEditorialTheme.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = null);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Pending'),
                      selected: _statusFilter == 'PENDING',
                      selectedColor: AdminEditorialTheme.accentGold,
                      backgroundColor: AdminEditorialTheme.surface,
                      labelStyle: TextStyle(
                        color: _statusFilter == 'PENDING' ? Colors.black : AdminEditorialTheme.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'PENDING');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Verified'),
                      selected: _statusFilter == 'VERIFIED',
                      selectedColor: AdminEditorialTheme.accentGold,
                      backgroundColor: AdminEditorialTheme.surface,
                      labelStyle: TextStyle(
                        color: _statusFilter == 'VERIFIED' ? Colors.black : AdminEditorialTheme.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'VERIFIED');
                      },
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Hide Test'),
                      selected: _hideTestWorkers,
                      selectedColor: const Color(0xFFD97706),
                      onSelected: (val) => setState(() => _hideTestWorkers = val),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Suspended'),
                      selected: _statusFilter == 'SUSPENDED',
                      selectedColor: AdminEditorialTheme.accentGold,
                      backgroundColor: AdminEditorialTheme.surface,
                      labelStyle: TextStyle(
                        color: _statusFilter == 'SUSPENDED' ? Colors.black : AdminEditorialTheme.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'SUSPENDED');
                      },
                    ),
                  ],
                ),
              );

              final searchField = TextField(
                controller: _searchController,
                style: const TextStyle(color: AdminEditorialTheme.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search by technician name or partner ID...',
                  hintStyle: const TextStyle(color: AdminEditorialTheme.textMuted, fontSize: 13),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AdminEditorialTheme.textMuted),
                  isDense: true,
                  fillColor: AdminEditorialTheme.surface,
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusSm),
                    borderSide: const BorderSide(color: AdminEditorialTheme.cardBorder),
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              );

              if (constraints.maxWidth < 650) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    searchField,
                    const SizedBox(height: 10),
                    chips,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 16),
                  chips,
                ],
              );
            },
          ),
        ),
        const Divider(height: 1, color: AdminEditorialTheme.subtleBorder),

        AdminPager(page: _page, hasNext: _allWorkers.length >= 20, onPage: (p) { _page = p; _loadWorkers(); }),

        // Workers List Body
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
                            style: const TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1F2937),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _loadWorkers,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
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
                                Icon(Icons.badge_outlined, color: Color(0xFF71717A), size: 36),
                                SizedBox(height: 12),
                                Text(
                                  'No Technicians Found',
                                  style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'No partner profiles matched your search or status filter.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final worker = filtered[index];
                            final id = worker['id']?.toString() ?? '';
                            final name = worker['fullName']?.toString() ?? 'Partner';
                            final status = worker['verificationStatus']?.toString() ?? 'PENDING';
                            final isOnline = worker['isOnline'] == true;
                            final rating = (worker['ratingAvg'] as num?)?.toStringAsFixed(1) ?? '5.0';
                            final totalJobs = (worker['totalJobs'] as num?) ?? 0;

                            Color statusColor = FixKaroTheme.softFawn;
                            if (status == 'VERIFIED') statusColor = FixKaroDesignSystem.successGreen;
                            if (status == 'SUSPENDED') statusColor = FixKaroDesignSystem.errorRose;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                    child: Text(
                                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'W',
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF4F4F5)),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => _showWorkerDetailModal(id),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 8,
                                            runSpacing: 4,
                                            children: [
                                              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              FixKaroStatusBadge(label: status, color: statusColor),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isOnline ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.12) : FixKaroTheme.mutedText.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  isOnline ? 'ONLINE' : 'OFFLINE',
                                                  style: TextStyle(
                                                    color: isOnline ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text('Partner ID: $id', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 12,
                                            runSpacing: 4,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                                                  const SizedBox(width: 4),
                                                  Text('$rating Rating', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                                ],
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.task_alt_rounded, color: Color(0xFF9CA3AF), size: 16),
                                                  const SizedBox(width: 4),
                                                  Text('$totalJobs Jobs Completed', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                                ],
                                              ),
                                              const Text('Tap to view profile', style: TextStyle(color: Color(0xFF2563EB), fontSize: 11, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  if (status == 'SUSPENDED')
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: FixKaroDesignSystem.successGreen,
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                                      label: const Text('Reactivate'),
                                      onPressed: () => _handleAccountAction(id, 'REACTIVATE', name),
                                    )
                                  else
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: FixKaroDesignSystem.errorRose,
                                        side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                      ),
                                      icon: const Icon(Icons.block_rounded, size: 16),
                                      label: const Text('Suspend'),
                                      onPressed: () => _handleAccountAction(id, 'SUSPEND', name),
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
}
