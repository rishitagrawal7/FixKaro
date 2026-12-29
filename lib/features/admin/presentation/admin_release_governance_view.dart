import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminReleaseGovernanceView extends StatefulWidget {
  const AdminReleaseGovernanceView({super.key});

  @override
  State<AdminReleaseGovernanceView> createState() => _AdminReleaseGovernanceViewState();
}

class _AdminReleaseGovernanceViewState extends State<AdminReleaseGovernanceView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _releases = [];
  String _selectedEnv = 'ALL';
  String _selectedStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadReleases();
  }

  Future<void> _loadReleases() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchReleases(
      environment: _selectedEnv == 'ALL' ? null : _selectedEnv,
      status: _selectedStatus == 'ALL' ? null : _selectedStatus,
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _releases = list;
      });
    }
  }

  void _showCreateReleaseDialog() {
    final componentCtrl = TextEditingController(text: 'Admin Web Portal');
    final versionCtrl = TextEditingController(text: 'v2.15.0');
    final changeRefCtrl = TextEditingController(text: 'CR-8830');
    final notesCtrl = TextEditingController(text: 'Indexes 62-66 Governance & Intelligence Release.');
    String env = 'STAGING';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Create Release Governance Record', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 450,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: componentCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Application / Component Name', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: versionCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Version Tag (e.g. v2.15.0)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('Target Environment: ', style: TextStyle(color: Colors.white)),
                        ChoiceChip(
                          label: const Text('STAGING'),
                          selected: env == 'STAGING',
                          onSelected: (val) => setDlgState(() => env = 'STAGING'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('PRODUCTION'),
                          selected: env == 'PRODUCTION',
                          onSelected: (val) => setDlgState(() => env = 'PRODUCTION'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: changeRefCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Change Reference (CR / Issue #)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Release Notes & Change Scope', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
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
                    if (componentCtrl.text.trim().isEmpty || versionCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    await _repository.createReleaseRecord(
                      appComponent: componentCtrl.text.trim(),
                      version: versionCtrl.text.trim(),
                      environment: env,
                      changeRef: changeRefCtrl.text.trim(),
                      notes: notesCtrl.text.trim(),
                    );
                    _loadReleases();
                  },
                  child: const Text('Create Draft Release'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showApprovalDialog(Map<String, dynamic> release) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Process Release Approval', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text('Approve release "${release['appComponent']} ${release['version']}" for deployment to ${release['environment']}?', style: const TextStyle(color: Colors.white)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              onPressed: () async {
                Navigator.pop(ctx);
                // The screen's context: this dialog's is gone once popped
                await runAdminAction(
                  this.context,
                  () => _repository.processReleaseApproval(release['id'], approvalStatus: 'APPROVED'),
                  failure: 'Release not approved',
                );
                _loadReleases();
              },
              child: const Text('Approve Release'),
            ),
          ],
        );
      },
    );
  }

  void _showRollbackDialog(Map<String, dynamic> release) {
    final rollbackTagCtrl = TextEditingController(text: 'v2.13.9-STABLE');
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Record Deployment Rollback', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Record rollback for ${release['appComponent']} ${release['version']} in ${release['environment']}.', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: rollbackTagCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Rollback Target Tag / Build Ref', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () async {
                Navigator.pop(ctx);
                await runAdminAction(
                  this.context,
                  () => _repository.updateReleaseStatus(release['id'], status: 'ROLLED_BACK', rollbackReference: rollbackTagCtrl.text.trim()),
                  failure: 'Rollback not recorded',
                );
                _loadReleases();
              },
              child: const Text('Mark Rolled Back'),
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
                    Text('Release & Deployment Governance Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Strict lifecycle controls: DRAFT ➔ APPROVAL_REQUIRED ➔ APPROVED ➔ DEPLOYED / ROLLED_BACK', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  ],
                ),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _showCreateReleaseDialog,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New Release Record'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _loadReleases,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Filters
            Row(
              children: [
                DropdownButton<String>(
                  value: _selectedEnv,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'DEVELOPMENT', 'STAGING', 'PRODUCTION'].map((e) => DropdownMenuItem(value: e, child: Text('Environment: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedEnv = val);
                      _loadReleases();
                    }
                  },
                ),
                const SizedBox(width: 16),
                DropdownButton<String>(
                  value: _selectedStatus,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'DRAFT', 'APPROVAL_REQUIRED', 'APPROVED', 'DEPLOYED', 'ROLLED_BACK'].map((e) => DropdownMenuItem(value: e, child: Text('Status: $e'))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                      _loadReleases();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.separated(
                itemCount: _releases.length,
                separatorBuilder: (c, i) => const SizedBox(height: 12),
                itemBuilder: (c, i) {
                  final rel = _releases[i];
                  final name = rel['appComponent'] ?? rel['appName'] ?? 'Release';
                  final version = rel['version']?.toString() ?? 'v1.0.0';
                  final env = rel['environment']?.toString() ?? 'STAGING';
                  final status = rel['status']?.toString() ?? 'DRAFT';
                  final changeRef = rel['changeRef'] ?? rel['changeReference'] ?? 'CR-N/A';
                  final notes = rel['notes'] ?? rel['releaseNotes'] ?? '';
                  final approval = rel['approvalStatus']?.toString() ?? 'DRAFT';
                  final rollbackRef = rel['rollbackReference']?.toString();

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
                                const Icon(Icons.rocket_launch_rounded, color: Color(0xFF3B82F6), size: 24),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('$name — $version', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                    Text('Env: $env • Change Ref: $changeRef', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                  ],
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: (status == 'DEPLOYED' ? Colors.green : status == 'ROLLED_BACK' ? Colors.red : Colors.amber).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(status, style: TextStyle(color: status == 'DEPLOYED' ? const Color(0xFF10B981) : status == 'ROLLED_BACK' ? const Color(0xFFEF4444) : const Color(0xFFF59E0B), fontWeight: FontWeight.bold, fontSize: 11)),
                                ),
                                if (approval != 'APPROVED' && status != 'DEPLOYED') ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    onPressed: () => _showApprovalDialog(rel),
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                    child: const Text('Approve'),
                                  ),
                                ],
                                if (status == 'APPROVED') ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    onPressed: () async {
                                      await runAdminAction(
                                        context,
                                        () => _repository.updateReleaseStatus(rel['id'], status: 'DEPLOYED'),
                                        failure: 'Deployment not recorded',
                                      );
                                      _loadReleases();
                                    },
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                                    child: const Text('Record Deployment'),
                                  ),
                                ],
                                if (status == 'DEPLOYED') ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () => _showRollbackDialog(rel),
                                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
                                    child: const Text('Rollback'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Notes: $notes', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        if (rollbackRef != null) ...[
                          const SizedBox(height: 4),
                          Text('Rollback Target Reference: $rollbackRef', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
