import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminContractsView extends StatefulWidget {
  const AdminContractsView({super.key});

  @override
  State<AdminContractsView> createState() => _AdminContractsViewState();
}

class _AdminContractsViewState extends State<AdminContractsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _contracts = [];
  List<Map<String, dynamic>> _alerts = [];

  String _searchQuery = '';
  String _selectedStatus = 'ALL';
  String _selectedType = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchContracts(
      search: _searchQuery,
      status: _selectedStatus == 'ALL' ? null : _selectedStatus,
      contractType: _selectedType == 'ALL' ? null : _selectedType,
    );
    final alertsList = await _repository.fetchContractAlerts();

    if (mounted) {
      setState(() {
        _isLoading = false;
        _contracts = list;
        _alerts = alertsList;
      });
    }
  }

  int get _activeCount => _contracts.where((c) => (c['status']?.toString().toUpperCase() ?? '') == 'ACTIVE').length;
  int get _expiringCount => _contracts.where((c) => (c['status']?.toString().toUpperCase() ?? '') == 'EXPIRING').length;
  int get _expiredCount => _contracts.where((c) => (c['status']?.toString().toUpperCase() ?? '') == 'EXPIRED').length;
  int get _pendingApprovalCount => _contracts.where((c) => (c['approvalStatus']?.toString().toUpperCase() ?? '') == 'PENDING_APPROVAL').length;

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'ACTIVE':
        return const Color(0xFF10B981);
      case 'EXPIRING':
        return const Color(0xFFF59E0B);
      case 'EXPIRED':
        return const Color(0xFFEF4444);
      case 'DRAFT':
        return const Color(0xFF6B7280);
      case 'TERMINATED':
        return const Color(0xFF8B5CF6);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  Color _getApprovalStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return const Color(0xFF10B981);
      case 'PENDING_APPROVAL':
        return const Color(0xFFF59E0B);
      case 'REJECTED':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF6B7280);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                Text(
                  'Contract & Legal Agreement Management',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Immutable versioned legal contracts, party entities, renewal reminders, and approval workflows.',
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
              ],
            ),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _showCreateContractDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create Contract'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF3B82F6),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            )
          ],
        ),
        const SizedBox(height: 24),

        // Metrics Row
        Row(
          children: [
            Expanded(child: _buildMetricCard('Total Contracts', _contracts.length.toString(), Icons.folder_shared_rounded, const Color(0xFF3B82F6))),
            const SizedBox(width: 16),
            Expanded(child: _buildMetricCard('Active Agreements', _activeCount.toString(), Icons.verified_user_rounded, const Color(0xFF10B981))),
            const SizedBox(width: 16),
            Expanded(child: _buildMetricCard('Expiring / Expired Alerts', '${_expiringCount + _expiredCount}', Icons.warning_amber_rounded, const Color(0xFFF59E0B))),
            const SizedBox(width: 16),
            Expanded(child: _buildMetricCard('Pending Approvals', _pendingApprovalCount.toString(), Icons.gavel_rounded, const Color(0xFF8B5CF6))),
          ],
        ),
        const SizedBox(height: 24),

        // Search & Filter Toolbar
        FixKaroSectionCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search by contract title, number, party name, or owner...',
                    hintStyle: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, color: FixKaroTheme.mutedText, size: 20),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFF1E293B),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                  onChanged: (val) {
                    _searchQuery = val;
                    _loadData();
                  },
                ),
              ),
              const SizedBox(width: 16),
              DropdownButton<String>(
                value: _selectedStatus,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                  DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                  DropdownMenuItem(value: 'EXPIRING', child: Text('Expiring Soon')),
                  DropdownMenuItem(value: 'EXPIRED', child: Text('Expired')),
                  DropdownMenuItem(value: 'DRAFT', child: Text('Draft')),
                  DropdownMenuItem(value: 'TERMINATED', child: Text('Terminated')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedStatus = val);
                    _loadData();
                  }
                },
              ),
              const SizedBox(width: 16),
              DropdownButton<String>(
                value: _selectedType,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Types')),
                  DropdownMenuItem(value: 'VENDOR', child: Text('Vendor Agreement')),
                  DropdownMenuItem(value: 'PARTNER', child: Text('Partner Agreement')),
                  DropdownMenuItem(value: 'BUSINESS_ACCOUNT', child: Text('Business Account')),
                  DropdownMenuItem(value: 'SERVICE_LEVEL_AGREEMENT', child: Text('SLA')),
                  DropdownMenuItem(value: 'EMPLOYMENT', child: Text('Employment')),
                  DropdownMenuItem(value: 'NDA', child: Text('NDA')),
                  DropdownMenuItem(value: 'CUSTOM', child: Text('Custom')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedType = val);
                    _loadData();
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Expiry Alert Banner (if any)
        if (_alerts.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active_rounded, color: Color(0xFFF59E0B), size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Renewal & Expiry Alert: ${_alerts.length} contract(s) require action (expiring within 30 days or approaching renewal).',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Contracts List
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_contracts.isEmpty)
          FixKaroSectionCard(
            padding: const EdgeInsets.all(48),
            child: Column(
              children: [
                const Icon(Icons.folder_off_rounded, color: FixKaroTheme.mutedText, size: 48),
                const SizedBox(height: 16),
                const Text('No Contract Records Found', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('Try adjusting your search criteria or create a new contract.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _contracts.length,
            separatorBuilder: (c, i) => const SizedBox(height: 12),
            itemBuilder: (c, i) {
              final cnt = _contracts[i];
              return _buildContractCard(cnt);
            },
          ),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(title, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildContractCard(Map<String, dynamic> cnt) {
    final id = cnt['id']?.toString() ?? '';
    final number = cnt['contractNumber']?.toString() ?? 'FK-CNT-2026';
    final title = cnt['title']?.toString() ?? 'Contract Agreement';
    final entityName = cnt['entityName']?.toString() ?? 'Entity Name';
    final type = cnt['contractType']?.toString() ?? 'VENDOR';
    final version = cnt['version'] ?? 1;
    final status = cnt['status']?.toString() ?? 'ACTIVE';
    final approvalStatus = cnt['approvalStatus']?.toString() ?? 'PENDING_APPROVAL';
    final startDate = cnt['startDate']?.toString() ?? 'N/A';
    final endDate = cnt['endDate']?.toString() ?? 'N/A';
    final linkedType = cnt['linkedEntityType']?.toString();

    final statusColor = _getStatusColor(status);
    final approvalColor = _getApprovalStatusColor(approvalStatus);

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.description_rounded, color: Color(0xFF3B82F6), size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3B82F6).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'v$version Immutable',
                            style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ref: $number • Party: $entityName • Type: $type',
                      style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: approvalColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Approval: $approvalStatus',
                      style: TextStyle(color: approvalColor, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Color(0xFF334155), height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.date_range_rounded, color: FixKaroTheme.mutedText, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Term: $startDate to $endDate',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    if (linkedType != null) ...[
                      const SizedBox(width: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Linked: $linkedType',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _sendRenewalReminder(id),
                    icon: const Icon(Icons.mark_email_read_rounded, size: 14),
                    label: const Text('Remind', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showNewVersionDialog(cnt),
                    icon: const Icon(Icons.history_edu_rounded, size: 14),
                    label: const Text('New Version', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _showContractDetailModal(id),
                    icon: const Icon(Icons.visibility_rounded, size: 14),
                    label: const Text('Details', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sendRenewalReminder(String contractId) async {
    final success = await _repository.sendContractRenewalReminder(contractId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Renewal reminder notification sent successfully.' : 'Failed to send renewal reminder.'),
          backgroundColor: success ? const Color(0xFF10B981) : const Color(0xFFEF4444),
        ),
      );
      if (success) _loadData();
    }
  }

  void _showCreateContractDialog() {
    final titleCtrl = TextEditingController();
    final entityNameCtrl = TextEditingController();
    final partyRegCtrl = TextEditingController();
    final partyEmailCtrl = TextEditingController();
    final partyPhoneCtrl = TextEditingController();
    final termsCtrl = TextEditingController();
    final docRefCtrl = TextEditingController();
    final linkedIdCtrl = TextEditingController();

    String contractType = 'VENDOR';
    String linkedType = 'NONE';
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(days: 365));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          title: const Text('Create New Contract', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 540,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Contract Title *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: contractType,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Contract Type *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                          items: const [
                            DropdownMenuItem(value: 'VENDOR', child: Text('Vendor Agreement')),
                            DropdownMenuItem(value: 'PARTNER', child: Text('Partner Agreement')),
                            DropdownMenuItem(value: 'BUSINESS_ACCOUNT', child: Text('Business Account')),
                            DropdownMenuItem(value: 'SERVICE_LEVEL_AGREEMENT', child: Text('Service Level Agreement')),
                            DropdownMenuItem(value: 'EMPLOYMENT', child: Text('Employment')),
                            DropdownMenuItem(value: 'NDA', child: Text('NDA')),
                            DropdownMenuItem(value: 'CUSTOM', child: Text('Custom')),
                          ],
                          onChanged: (val) => setDlgState(() => contractType = val ?? 'VENDOR'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: linkedType,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Linked System *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                          items: const [
                            DropdownMenuItem(value: 'NONE', child: Text('None / Standalone')),
                            DropdownMenuItem(value: 'VENDOR', child: Text('Linked Vendor System')),
                            DropdownMenuItem(value: 'PARTNER', child: Text('Linked Partner Account')),
                            DropdownMenuItem(value: 'BUSINESS_ACCOUNT', child: Text('Linked Corporate Account')),
                          ],
                          onChanged: (val) => setDlgState(() => linkedType = val ?? 'NONE'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: entityNameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Party / Entity Name *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: partyRegCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Registration No / GSTIN', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: partyEmailCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Contact Email', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: partyPhoneCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(labelText: 'Contact Phone', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                        ),
                      ),
                      if (linkedType != 'NONE') ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: linkedIdCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Linked Entity Record ID', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: startDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) setDlgState(() => startDate = picked);
                          },
                          icon: const Icon(Icons.calendar_today_rounded, size: 16),
                          label: Text('Start: ${startDate.toIso8601String().split('T')[0]}'),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: endDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) setDlgState(() => endDate = picked);
                          },
                          icon: const Icon(Icons.event_rounded, size: 16),
                          label: Text('End: ${endDate.toIso8601String().split('T')[0]}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: termsCtrl,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Terms Summary (v1)', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: docRefCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Document Reference URL / Vault Key', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || entityNameCtrl.text.trim().isEmpty) return;

                Navigator.pop(ctx);
                final ok = await _repository.createContract(
                  title: titleCtrl.text.trim(),
                  contractType: contractType,
                  entityName: entityNameCtrl.text.trim(),
                  partyRegistrationNo: partyRegCtrl.text.trim().isEmpty ? null : partyRegCtrl.text.trim(),
                  partyContactEmail: partyEmailCtrl.text.trim().isEmpty ? null : partyEmailCtrl.text.trim(),
                  partyContactPhone: partyPhoneCtrl.text.trim().isEmpty ? null : partyPhoneCtrl.text.trim(),
                  startDate: startDate.toIso8601String().split('T')[0],
                  endDate: endDate.toIso8601String().split('T')[0],
                  termsSummary: termsCtrl.text.trim().isEmpty ? null : termsCtrl.text.trim(),
                  documentRef: docRefCtrl.text.trim().isEmpty ? null : docRefCtrl.text.trim(),
                  linkedEntityType: linkedType == 'NONE' ? null : linkedType,
                  linkedEntityId: linkedIdCtrl.text.trim().isEmpty ? null : linkedIdCtrl.text.trim(),
                );

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok ? 'Contract record created successfully.' : 'Failed to create contract.'),
                      backgroundColor: ok ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  );
                  if (ok) _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
              child: const Text('Save Contract'),
            ),
          ],
        ),
      ),
    );
  }

  void _showNewVersionDialog(Map<String, dynamic> cnt) {
    final id = cnt['id']?.toString() ?? '';
    final currentVer = cnt['version'] ?? 1;
    final termsCtrl = TextEditingController(text: cnt['termsSummary']?.toString() ?? '');
    final docRefCtrl = TextEditingController(text: cnt['documentRef']?.toString() ?? '');
    final reasonCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: Text('Create Immutable Version v${currentVer + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Note: Contracts are immutable by version. Previous versions will remain preserved in version history.',
                style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason for Revision *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: termsCtrl,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Revised Terms Summary *', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: docRefCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Updated Document Reference URL', labelStyle: TextStyle(color: FixKaroTheme.mutedText)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (termsCtrl.text.trim().isEmpty) return;

              Navigator.pop(ctx);
              final ok = await _repository.createContractVersion(
                id,
                termsSummary: termsCtrl.text.trim(),
                documentRef: docRefCtrl.text.trim().isEmpty ? null : docRefCtrl.text.trim(),
                changeReason: reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
              );

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok ? 'Created contract version v${currentVer + 1}.' : 'Failed to create new version.'),
                    backgroundColor: ok ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  ),
                );
                if (ok) _loadData();
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
            child: const Text('Publish New Version'),
          ),
        ],
      ),
    );
  }

  void _showContractDetailModal(String contractId) async {
    final detail = await _repository.fetchContractDetail(contractId);
    if (!mounted || detail == null) return;

    final notesCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final versions = (detail['versions'] as List?) ?? [];
          final auditLogs = (detail['auditLogs'] as List?) ?? [];
          final approvalStatus = detail['approvalStatus']?.toString() ?? 'PENDING_APPROVAL';

          return Container(
            padding: const EdgeInsets.all(24),
            height: MediaQuery.of(context).size.height * 0.85,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail['title']?.toString() ?? 'Contract Detail',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Ref: ${detail['contractNumber'] ?? 'FK-CNT'} • Owner: ${detail['owner'] ?? 'admin'}',
                          style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFF334155)),
                const SizedBox(height: 12),

                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Approval Action Section
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Approval Workflow', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _getApprovalStatusColor(approvalStatus).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(approvalStatus, style: TextStyle(color: _getApprovalStatusColor(approvalStatus), fontWeight: FontWeight.bold, fontSize: 11)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: notesCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                                decoration: const InputDecoration(
                                  hintText: 'Enter approval or rejection notes...',
                                  hintStyle: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      await _repository.processContractApproval(contractId, action: 'APPROVE', notes: notesCtrl.text.trim());
                                      if (mounted) {
                                        Navigator.of(ctx).pop();
                                        _loadData();
                                      }
                                    },
                                    icon: const Icon(Icons.check_circle_rounded, size: 16),
                                    label: const Text('Approve'),
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      await _repository.processContractApproval(contractId, action: 'REJECT', notes: notesCtrl.text.trim());
                                      if (mounted) {
                                        Navigator.of(ctx).pop();
                                        _loadData();
                                      }
                                    },
                                    icon: const Icon(Icons.cancel_rounded, size: 16),
                                    label: const Text('Reject'),
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      await _repository.updateContractStatus(contractId, status: 'TERMINATED', reason: notesCtrl.text.trim());
                                      if (mounted) {
                                        Navigator.of(ctx).pop();
                                        _loadData();
                                      }
                                    },
                                    icon: const Icon(Icons.block_rounded, size: 16),
                                    label: const Text('Terminate'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Version History Section (Immutable Versions)
                        const Text('Immutable Version History Timeline', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 8),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: versions.length,
                          itemBuilder: (c, idx) {
                            final v = versions[idx];
                            final verNum = v['version'] ?? (idx + 1);
                            final terms = v['termsSummary']?.toString() ?? 'Terms version';
                            final doc = v['documentRef']?.toString();
                            final createdBy = v['createdBy']?.toString() ?? 'admin';
                            final createdAt = v['createdAt']?.toString() ?? '';

                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF3B82F6).withValues(alpha: 0.2),
                                  child: Text('v$verNum', style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold, fontSize: 12)),
                                ),
                                title: Text('Terms: $terms', style: const TextStyle(color: Colors.white, fontSize: 13)),
                                subtitle: Text('Created by: $createdBy • Date: $createdAt${doc != null ? ' • Doc: $doc' : ''}', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),

                        // Reminders & Audit Log Section
                        const Text('Audit & Reminders Log', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 8),
                        if (auditLogs.isEmpty)
                          const Text('No audit logs recorded.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12))
                        else
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: auditLogs.length,
                            itemBuilder: (c, idx) {
                              final log = auditLogs[idx];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    const Icon(Icons.history_rounded, color: FixKaroTheme.mutedText, size: 14),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${log['timestamp'] ?? ''} - ${log['action'] ?? ''}: ${log['details'] ?? ''} (by ${log['actor'] ?? 'system'})',
                                        style: const TextStyle(color: Colors.white70, fontSize: 12),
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
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
