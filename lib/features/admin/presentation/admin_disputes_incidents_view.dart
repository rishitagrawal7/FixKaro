import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'unsaved_tool_gate.dart';
import 'admin_action_dialog.dart';

class AdminDisputesIncidentsView extends StatefulWidget {
  const AdminDisputesIncidentsView({
    super.key,
    this.initialDisputes,
    this.initialIncidents,
  });

  final List<Map<String, dynamic>>? initialDisputes;
  final List<Map<String, dynamic>>? initialIncidents;

  @override
  State<AdminDisputesIncidentsView> createState() => _AdminDisputesIncidentsViewState();
}

class _AdminDisputesIncidentsViewState extends State<AdminDisputesIncidentsView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _disputes = [];
  List<Map<String, dynamic>> _incidents = [];
  String _disputeSearchQuery = '';
  String _disputeStatusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialDisputes != null || widget.initialIncidents != null) {
      _disputes = widget.initialDisputes ?? [];
      _incidents = widget.initialIncidents ?? [];
      _isLoading = false;
    } else {
      _loadData();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final disputes = await _repository.fetchDisputes();
      final incidents = await _repository.fetchIncidents();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _disputes = disputes;
        _incidents = incidents;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load disputes and incidents.';
        });
      }
    }
  }

  /// The list has no messages; only the detail route does.
  void _showMessages(String disputeId) {
    final detail = _repository.fetchDisputeDetail(disputeId);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Messages'),
        content: SizedBox(
          width: 480,
          child: FutureBuilder<Map<String, dynamic>?>(
            future: detail,
            builder: (ctx, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
              }
              final messages = snapshot.data?['messages'];
              if (messages is! List) return const Text('Could not load the messages.');
              if (messages.isEmpty) return const Text('No messages on this ticket.');
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final m in messages.whereType<Map>())
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(m['messageText']?.toString() ?? ''),
                        subtitle: Text([
                          m['senderRole']?.toString(),
                          DateTime.tryParse(m['createdAt']?.toString() ?? '')?.toLocal().toString().substring(0, 16),
                        ].whereType<String>().join(' · ')),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _handleDisputeResolution(String disputeId, String newStatus) async {
    final notesController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Update Dispute Status to $newStatus', style: const TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter resolution summary / staff action notes:', style: TextStyle(color: Color(0xFF94A3B8))),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Resolution Summary',
                labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                hintText: 'e.g., Customer compensated ₹300, Worker completed follow-up review',
                hintStyle: TextStyle(color: Colors.grey),
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: newStatus == 'RESOLVED' ? FixKaroDesignSystem.successGreen : const Color(0xFF2563EB),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(newStatus == 'RESOLVED' ? 'Confirm Resolution' : 'Update Status'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final note = notesController.text.trim();
    // The real tickets; the old "dispute action" call only knew two built-in samples
    await runAdminAction(
      context,
      () => _repository.updateDisputeStatus(
        disputeId,
        status: newStatus == 'ACTION_REQUIRED' ? 'IN_PROGRESS' : newStatus,
        resolutionNotes: note,
      ),
      failure: 'Dispute not updated',
      success: 'Dispute marked as $newStatus.',
    );
    if (mounted) _loadData();
  }

  Future<void> _handleAddInternalNote(String disputeId) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Add Internal Staff Note', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: noteCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Internal Note (Hidden from Customer/Worker)',
            labelStyle: TextStyle(color: Color(0xFF94A3B8)),
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save Note'),
          ),
        ],
      ),
    );

    if (ok == true && noteCtrl.text.trim().isNotEmpty && mounted) {
      final success = await _repository.disputeAction(
        disputeId: disputeId,
        action: 'ADD_NOTE',
        internalNote: noteCtrl.text.trim(),
      );
      if (mounted && success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Internal staff note recorded.'), backgroundColor: FixKaroDesignSystem.successGreen),
        );
        _loadData();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not saved: the server did not store the note.'), backgroundColor: FixKaroDesignSystem.errorRose),
        );
      }
    }
  }

  Future<void> _handleCreateIncident() async {
    final typeController = TextEditingController(text: 'SAFETY_VIOLATION');
    final severityController = TextEditingController(text: 'HIGH');
    final entityIdController = TextEditingController();
    final descController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Trust & Safety Incident'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: typeController,
                decoration: const InputDecoration(labelText: 'Incident Type', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: severityController,
                decoration: const InputDecoration(labelText: 'Severity (LOW, MEDIUM, HIGH, CRITICAL)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: entityIdController,
                decoration: const InputDecoration(labelText: 'Entity ID (Worker/Customer/Booking UUID)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descController,
                decoration: const InputDecoration(labelText: 'Description / Notes', border: OutlineInputBorder()),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (entityIdController.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Log Incident'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await _repository.createIncident(
      incidentType: typeController.text.trim(),
      severity: severityController.text.trim(),
      entityId: entityIdController.text.trim(),
      description: descController.text.trim().isNotEmpty ? descController.text.trim() : null,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Incident logged successfully.'), backgroundColor: FixKaroDesignSystem.errorRose),
      );
      _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to record incident.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredDisputes = _disputes.where((d) {
      final status = d['status']?.toString() ?? '';
      final subject = (d['subject']?.toString() ?? d['category']?.toString() ?? '').toLowerCase();
      final id = (d['id']?.toString() ?? '').toLowerCase();
      final bookingId = (d['bookingId']?.toString() ?? '').toLowerCase();
      final query = _disputeSearchQuery.toLowerCase();

      final matchesQuery = query.isEmpty || subject.contains(query) || id.contains(query) || bookingId.contains(query);
      final matchesStatus = _disputeStatusFilter == 'ALL' || status == _disputeStatusFilter;

      return matchesQuery && matchesStatus;
    }).toList();

    final isPhone = MediaQuery.sizeOf(context).width < 600;

    return Column(
      children: [
        // Editorial Page Header. Not on a phone: it took the whole screen and left no room for the
        // disputes themselves, so there it is just the button
        // Logging an incident does not save it yet, so the button is offered only with unsaved tools on
        if (isPhone && unsavedToolsEnabled())
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.add_alert_rounded, size: 16, color: AdminEditorialTheme.errorRose),
              label: const Text('Log Incident', style: TextStyle(color: AdminEditorialTheme.errorRose)),
              onPressed: _handleCreateIncident,
            ),
          )
        else if (!isPhone)
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 12),
          child: AdminEditorialHeader(
            eyebrow: 'FIXKARO / TRUST & SAFETY',
            title: 'Dispute & Resolution Desk',
            subtitle: 'Manage customer complaints, worker grievances, and trust & safety incidents',
            statusBadgeText: 'AUDIT ENFORCED',
            action: !unsavedToolsEnabled() ? null : ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminEditorialTheme.errorRose,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusSm)),
              ),
              icon: const Icon(Icons.add_alert_rounded, size: 16),
              label: const Text('Log Incident', style: TextStyle(fontWeight: FontWeight.w700)),
              onPressed: _handleCreateIncident,
            ),
          ),
        ),

        // Tabs Header
        Container(
          color: AdminEditorialTheme.surface,
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _tabController,
                  labelColor: AdminEditorialTheme.textPrimary,
                  unselectedLabelColor: AdminEditorialTheme.textMuted,
                  indicatorColor: AdminEditorialTheme.accentGold,
                  indicatorWeight: 3,
                  tabs: const [
                    Tab(text: 'Dispute Resolution Desk'),
                    Tab(text: 'Trust & Safety Incidents'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AdminEditorialTheme.subtleBorder),

        // Search & Filter Header Bar for Disputes
        if (_tabController.index == 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
            color: AdminEditorialTheme.background,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (val) => setState(() => _disputeSearchQuery = val),
                    style: const TextStyle(color: AdminEditorialTheme.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search disputes by ID, subject, or booking...',
                      hintStyle: const TextStyle(color: AdminEditorialTheme.textMuted, fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AdminEditorialTheme.textMuted),
                      fillColor: AdminEditorialTheme.surface,
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusSm),
                        borderSide: const BorderSide(color: AdminEditorialTheme.cardBorder),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: AdminEditorialTheme.surface,
                    borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusSm),
                    border: Border.all(color: AdminEditorialTheme.cardBorder),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      dropdownColor: AdminEditorialTheme.surfaceElevated,
                      style: const TextStyle(color: AdminEditorialTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                      value: _disputeStatusFilter,
                      items: const [
                        DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                        DropdownMenuItem(value: 'OPEN', child: Text('OPEN')),
                        DropdownMenuItem(value: 'IN_PROGRESS', child: Text('IN_PROGRESS')),
                        DropdownMenuItem(value: 'RESOLVED', child: Text('RESOLVED')),
                        DropdownMenuItem(value: 'CLOSED', child: Text('CLOSED')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _disputeStatusFilter = val);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Tabs Body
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
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Disputes Tab
                        filteredDisputes.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Disputes Found', description: 'All partner and customer dispute tickets resolved.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                                itemCount: filteredDisputes.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final d = filteredDisputes[index];
                                  final id = d['id']?.toString() ?? '';
                                  final bookingId = d['bookingId']?.toString() ?? d['bookingReference']?.toString();
                                  final subject = d['subject']?.toString() ?? d['category']?.toString() ?? 'Support Dispute';
                                  final status = d['status']?.toString() ?? 'OPEN';
                                  final reporterMap = d['reporter'] as Map?;
                                  final reporterName = reporterMap?['name']?.toString() ?? d['workerName']?.toString() ?? 'Reporter';
                                  final reporterRole = reporterMap?['role']?.toString() ?? (d['workerName'] != null ? 'WORKER' : 'CUSTOMER');
                                  final category = d['category']?.toString() ?? 'General';
                                  final evidence = d['evidenceReference']?.toString();
                                  final assignedStaff = d['assignedAdmin']?.toString() ?? 'Unassigned';
                                  final resolution = d['resolution']?.toString();
                                  final warrantyClaimId = d['warrantyClaimId']?.toString();
                                  final ticketId = d['ticketId']?.toString();
                                  final adminReply = d['adminReply']?.toString();
                                  final description = d['description']?.toString() ?? '';
                                  final timeline = (d['timeline'] as List? ?? []);

                                  Color statusColor = FixKaroDesignSystem.errorRose;
                                  if (status == 'RESOLVED') statusColor = FixKaroDesignSystem.successGreen;
                                  if (status == 'UNDER_REVIEW') statusColor = const Color(0xFFFBBF24);
                                  if (status == 'ACTION_REQUIRED') statusColor = Colors.orange;
                                  if (status == 'CLOSED') statusColor = Colors.grey;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    // Buttons below the text, which they squeezed out on a phone
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                      Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.support_agent_rounded, color: statusColor, size: 28),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      subject.replaceAll('_', ' '),
                                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: status, color: statusColor),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Reporter: $reporterName ($reporterRole) • Category: $category',
                                                style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Booking: #${bookingId ?? id} • Assigned: $assignedStaff • Timeline: ${timeline.length} events',
                                                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                              ),
                                              if (description.isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Text(description, style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13)),
                                              ],
                                              if (d['payoutHold'] == true) ...[
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'PAYOUTS PAUSED for this worker until this is resolved',
                                                  style: TextStyle(color: Color(0xFFFBBF24), fontSize: 12, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                              if (warrantyClaimId != null && warrantyClaimId.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text('Warranty Claim: #$warrantyClaimId', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 12, fontWeight: FontWeight.w600)),
                                              ],
                                              if (ticketId != null && ticketId.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text('Customer Ticket: #$ticketId', style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 12)),
                                              ],
                                              if (adminReply != null && adminReply.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text('Admin Reply (Customer Visible): $adminReply', style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 12)),
                                              ],
                                              if (evidence != null && evidence.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text('Evidence Ref: $evidence', style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12)),
                                              ],
                                              if (resolution != null && resolution.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text('Resolution: $resolution', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 12, fontWeight: FontWeight.bold)),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                      ),
                                        const SizedBox(height: 12),
                                        Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                alignment: WrapAlignment.end,
                                                children: [
                                                OutlinedButton.icon(
                                                  icon: const Icon(Icons.forum_outlined, size: 14),
                                                  label: const Text('Messages'),
                                                  onPressed: () => _showMessages(id),
                                                ),
                                                OutlinedButton.icon(
                                                  icon: const Icon(Icons.note_add_rounded, size: 14),
                                                  label: const Text('Note'),
                                                  onPressed: () => _handleAddInternalNote(id),
                                                ),
                                                OutlinedButton.icon(
                                                  icon: const Icon(Icons.reply_rounded, size: 14),
                                                  label: const Text('Reply to Customer'),
                                                  // It used to save a staff-only note, so the customer never got the "reply"
                                                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                                    content: Text('Not sent: the server cannot send a reply to the customer yet. Call them, or use Note for staff only.'),
                                                    backgroundColor: Colors.orange,
                                                  )),
                                                ),
                                                if (bookingId != null && bookingId.isNotEmpty)
                                                  OutlinedButton.icon(
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: FixKaroDesignSystem.errorRose,
                                                      side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                                    ),
                                                    icon: const Icon(Icons.currency_rupee_rounded, size: 14),
                                                    label: const Text('Issue Refund'),
                                                    onPressed: () => _handleDisputeResolution(id, 'RESOLVED'),
                                                  ),
                                                if (status != 'RESOLVED' && status != 'CLOSED') ...[
                                                  OutlinedButton(
                                                    onPressed: () => _handleDisputeResolution(id, 'ACTION_REQUIRED'),
                                                    child: const Text('Escalate'),
                                                  ),
                                                  ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                                      foregroundColor: Colors.white,
                                                    ),
                                                    icon: const Icon(Icons.check_rounded, size: 16),
                                                    label: const Text('Resolve'),
                                                    onPressed: () => _handleDisputeResolution(id, 'RESOLVED'),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Incidents Tab
                        _incidents.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Incidents', description: 'Zero Trust & Safety incidents logged.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                                itemCount: _incidents.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final inc = _incidents[index];
                                  final incId = inc['id']?.toString() ?? '';
                                  final type = inc['incidentType']?.toString() ?? 'SAFETY';
                                  final severity = inc['severity']?.toString() ?? 'MEDIUM';
                                  final status = inc['status']?.toString() ?? 'OPEN';
                                  final entityId = inc['entityId']?.toString() ?? 'Unknown';
                                  final desc = inc['description']?.toString();

                                  Color sevColor = FixKaroDesignSystem.errorRose;
                                  if (severity == 'LOW') sevColor = FixKaroTheme.mutedText;
                                  if (severity == 'MEDIUM') sevColor = Colors.orange;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(Icons.warning_amber_rounded, color: sevColor, size: 28),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      type.replaceAll('_', ' '),
                                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: severity, color: sevColor),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: status, color: status == 'OPEN' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text('Incident ID: $incId • Entity: $entityId', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              if (desc != null && desc.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(desc, style: const TextStyle(fontSize: 13)),
                                              ],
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
    );
  }
}
