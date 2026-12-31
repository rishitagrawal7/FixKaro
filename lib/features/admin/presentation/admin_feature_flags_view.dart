import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminFeatureFlagsView extends StatefulWidget {
  const AdminFeatureFlagsView({super.key});

  @override
  State<AdminFeatureFlagsView> createState() => _AdminFeatureFlagsViewState();
}

class _AdminFeatureFlagsViewState extends State<AdminFeatureFlagsView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _flags = [];
  int _selectedTab = 0; // 0: Remote Feature Flags, 1: Emergency & Kill-Switch Controls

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
      final flags = await _repository.fetchAdminFeatureFlags();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _flags = flags;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load feature flags and emergency controls.';
        });
      }
    }
  }

  Future<void> _handleToggle(Map<String, dynamic> flag) async {
    final key = flag['key']?.toString() ?? '';
    final currentVal = flag['enabled'] == true;
    final newVal = !currentVal;
    final category = flag['category']?.toString() ?? 'FEATURE';
    final isEmergency = category == 'EMERGENCY';

    if (isEmergency) {
      // High-impact confirmation dialog
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1F2937),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 24),
              const SizedBox(width: 8),
              Text(
                'Confirm Emergency Action',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to ${newVal ? "ACTIVATE" : "DEACTIVATE"} kill-switch "$key"?\n\n'
            'This action immediately takes effect across all clients and is recorded in the immutable audit log.',
            style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: newVal ? Colors.redAccent : FixKaroDesignSystem.successGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(newVal ? 'Activate Kill-Switch' : 'Deactivate / Restore'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final success = await _repository.updateFeatureFlag(key: key, enabled: newVal);
    if (success) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Flag "$key" updated to ${newVal ? "ENABLED" : "DISABLED"}'),
            backgroundColor: newVal ? FixKaroDesignSystem.successGreen : Colors.orange,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      _loadData();
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_repository.lastFeatureFlagError ?? 'Failed to update flag. Please try again.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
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
            Text(_errorMessage!, style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final featureFlags = _flags.where((f) => (f['category']?.toString() ?? 'FEATURE') != 'EMERGENCY').toList();
    final emergencyFlags = _flags.where((f) => (f['category']?.toString() ?? '') == 'EMERGENCY').toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remote Feature Flags & Emergency Controls',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Server-authoritative feature gating, instant remote rollout & operational kill-switch controls',
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                ),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1F2937),
                foregroundColor: const Color(0xFFD5B572),
                side: const BorderSide(color: Color(0xFF374151)),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh'),
              onPressed: _loadData,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text('Feature Controls (${featureFlags.length})'),
              selected: _selectedTab == 0,
              onSelected: (_) => setState(() => _selectedTab = 0),
              selectedColor: const Color(0xFF2563EB),
              labelStyle: TextStyle(
                color: _selectedTab == 0 ? Colors.white : const Color(0xFF9CA3AF),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 12),
            ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emergency_rounded, size: 14, color: Colors.redAccent),
                  const SizedBox(width: 6),
                  Flexible(child: Text('Emergency & Kill-Switches (${emergencyFlags.length})')),
                ],
              ),
              selected: _selectedTab == 1,
              onSelected: (_) => setState(() => _selectedTab = 1),
              selectedColor: Colors.redAccent.withValues(alpha: 0.25),
              labelStyle: TextStyle(
                color: _selectedTab == 1 ? Colors.redAccent : const Color(0xFF9CA3AF),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_selectedTab == 0) ...[
          // Feature Flags
          if (featureFlags.isEmpty)
            const FixKaroEmptyState(title: 'No Feature Flags', description: 'No feature flags found on server.')
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: featureFlags.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final f = featureFlags[idx];
                final isEnabled = f['enabled'] == true;
                final key = f['key']?.toString() ?? '';
                final label = f['label']?.toString() ?? key;
                final desc = f['description']?.toString() ?? '';
                final category = f['category']?.toString() ?? 'FEATURE';

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isEnabled ? const Color(0xFF1F2937) : Colors.redAccent.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.toggle_on_rounded,
                        color: isEnabled ? FixKaroDesignSystem.successGreen : const Color(0xFF6B7280),
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(label: category, color: const Color(0xFF60A5FA)),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text('Key: $key', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontFamily: 'monospace')),
                            if (desc.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(desc, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                              ),
                          ],
                        ),
                      ),
                      Switch(
                        value: isEnabled,
                        onChanged: (_) => _handleToggle(f),
                        activeThumbColor: FixKaroDesignSystem.successGreen,
                      ),
                    ],
                  ),
                );
              },
            ),
        ] else ...[
          // Emergency & Kill-Switches
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Colors.redAccent, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Emergency kill-switches immediately block critical actions platform-wide without redeployment. Super Admin privileges required.',
                    style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          if (emergencyFlags.isEmpty)
            const FixKaroEmptyState(title: 'No Emergency Controls', description: 'No emergency kill-switch controls found.')
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: emergencyFlags.length,
              separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final f = emergencyFlags[idx];
                final isKillSwitchActive = f['enabled'] == true;
                final key = f['key']?.toString() ?? '';
                final label = f['label']?.toString() ?? key;
                final desc = f['description']?.toString() ?? '';

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isKillSwitchActive
                        ? Colors.redAccent.withValues(alpha: 0.12)
                        : const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isKillSwitchActive
                          ? Colors.redAccent.withValues(alpha: 0.5)
                          : const Color(0xFF1F2937),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isKillSwitchActive ? Icons.warning_rounded : Icons.shield_rounded,
                        color: isKillSwitchActive ? Colors.redAccent : FixKaroDesignSystem.successGreen,
                        size: 26,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(
                                  label: isKillSwitchActive ? 'ACTIVE SHUTDOWN' : 'NORMAL / NOMINAL',
                                  color: isKillSwitchActive ? Colors.redAccent : FixKaroDesignSystem.successGreen,
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text('Key: $key', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontFamily: 'monospace')),
                            if (desc.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(desc, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                              ),
                          ],
                        ),
                      ),
                      Switch(
                        value: isKillSwitchActive,
                        onChanged: (_) => _handleToggle(f),
                        activeThumbColor: Colors.redAccent,
                        inactiveThumbColor: const Color(0xFF6B7280),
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
