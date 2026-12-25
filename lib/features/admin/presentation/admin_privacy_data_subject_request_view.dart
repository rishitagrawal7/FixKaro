import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminPrivacyDataSubjectRequestView extends StatefulWidget {
  const AdminPrivacyDataSubjectRequestView({super.key});

  @override
  State<AdminPrivacyDataSubjectRequestView> createState() =>
      _AdminPrivacyDataSubjectRequestViewState();
}

class _AdminPrivacyDataSubjectRequestViewState
    extends State<AdminPrivacyDataSubjectRequestView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _requests = [];
  String _typeFilter = 'ALL';
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchPrivacyRequests(
      requestType: _typeFilter == 'ALL' ? null : _typeFilter,
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _requests = res;
      _isLoading = false;
    });
  }

  void _showCreateDialog() {
    final customerCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    String requestType = 'ACCESS';

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('New Privacy Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: customerCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Customer ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                dropdownColor: const Color(0xFF1E293B),
                initialValue: requestType,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Request Type', labelStyle: TextStyle(color: Colors.white70)),
                items: const [
                  DropdownMenuItem(value: 'ACCESS', child: Text('Data Access Request')),
                  DropdownMenuItem(value: 'CORRECTION', child: Text('Data Correction Request')),
                  DropdownMenuItem(value: 'DELETION', child: Text('Data Deletion / Anonymization Request')),
                ],
                onChanged: (val) => requestType = val!,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Request Details', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (customerCtrl.text.trim().isEmpty) return;
                final ok = await _repository.createPrivacyRequest(
                  customerId: customerCtrl.text.trim(),
                  requestType: requestType,
                  details: detailsCtrl.text.trim(),
                );
                if (!mounted) return;
                if (!ok) {
                  ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Privacy request not created'), backgroundColor: Colors.red));
                  return;
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _loadData();
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('Create Request'),
            ),
          ],
        );
      },
    );
  }

  void _showUpdateStatusDialog(Map<String, dynamic> item) {
    String selectedStatus = item['status'] ?? 'SUBMITTED';
    final notesCtrl = TextEditingController(text: item['adminNotes'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Process Request ${item['id']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                dropdownColor: const Color(0xFF1E293B),
                initialValue: selectedStatus,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Status', labelStyle: TextStyle(color: Colors.white70)),
                items: const [
                  DropdownMenuItem(value: 'SUBMITTED', child: Text('SUBMITTED')),
                  DropdownMenuItem(value: 'VERIFIED', child: Text('VERIFIED')),
                  DropdownMenuItem(value: 'IN_PROGRESS', child: Text('IN_PROGRESS')),
                  DropdownMenuItem(value: 'COMPLETED', child: Text('COMPLETED')),
                  DropdownMenuItem(value: 'REJECTED', child: Text('REJECTED')),
                ],
                onChanged: (val) => selectedStatus = val!,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Admin Processing Notes', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () async {
                final ok = await _repository.updatePrivacyRequestStatus(
                  item['id'],
                  status: selectedStatus,
                  adminNotes: notesCtrl.text.trim(),
                );
                if (ok && mounted) {
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('Update Status'),
            ),
          ],
        );
      },
    );
  }

  void _toggleLegalHold(Map<String, dynamic> item) {
    bool currentHold = item['legalHold'] == true;
    final reasonCtrl = TextEditingController(text: item['legalHoldReason'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text(
            currentHold ? 'Release Legal Hold' : 'Place Statutory Legal Hold',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                currentHold
                    ? 'Releasing legal hold will allow deletion/anonymization requests to proceed if eligible.'
                    : 'Placing a legal hold prevents deletion/anonymization of records under statutory/legal requirements.',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Legal Hold Reason', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () async {
                final ok = await _repository.togglePrivacyLegalHold(
                  item['id'],
                  legalHold: !currentHold,
                  legalHoldReason: reasonCtrl.text.trim(),
                );
                if (ok && mounted) {
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: currentHold ? Colors.orange : Colors.red),
              child: Text(currentHold ? 'Release Hold' : 'Impose Legal Hold'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade600),
              ),
              child: const Row(
                children: [
                  Icon(Icons.gavel_rounded, color: Colors.amber, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Legal Review Notice: DPDP / Privacy consent wording, retention timelines, and statutory notices must be reviewed by a qualified lawyer before production launch.',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Privacy & Data Subject Request Center (DPDP / GDPR)',
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Customer data access, correction, anonymization, statutory legal holds, and SLA deadlines',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _showCreateDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('New Request'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _typeFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Request Types')),
                    DropdownMenuItem(value: 'ACCESS', child: Text('Access')),
                    DropdownMenuItem(value: 'CORRECTION', child: Text('Correction')),
                    DropdownMenuItem(value: 'DELETION', child: Text('Deletion / Anonymization')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _typeFilter = val);
                      _loadData();
                    }
                  },
                ),
                const SizedBox(width: 16),
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _statusFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                    DropdownMenuItem(value: 'SUBMITTED', child: Text('Submitted')),
                    DropdownMenuItem(value: 'VERIFIED', child: Text('Verified')),
                    DropdownMenuItem(value: 'IN_PROGRESS', child: Text('In Progress')),
                    DropdownMenuItem(value: 'COMPLETED', child: Text('Completed')),
                    DropdownMenuItem(value: 'REJECTED', child: Text('Rejected')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _statusFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _requests.isEmpty
                      ? const Center(child: Text('No privacy data subject requests found.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _requests.length,
                          itemBuilder: (context, index) {
                            final item = _requests[index];
                            final hasLegalHold = item['legalHold'] == true;
                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Req #${item['id'].toString().substring(0, 8)} • ${item['requestType']}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                        ),
                                        const SizedBox(width: 12),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: item['status'] == 'COMPLETED' ? Colors.green.withValues(alpha: 0.2) : Colors.amber.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            item['status'] ?? 'SUBMITTED',
                                            style: TextStyle(
                                              color: item['status'] == 'COMPLETED' ? Colors.green : Colors.amber,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (hasLegalHold) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.red.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              'LEGAL HOLD ACTIVE',
                                              style: TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text('Customer ID: ${item['customerId']}', style: const TextStyle(color: Colors.white70)),
                                    Text('Details: ${item['details'] ?? "N/A"}', style: const TextStyle(color: Colors.white70)),
                                    if (item['deadlineDate'] != null)
                                      Text('Deadline: ${item['deadlineDate']}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        OutlinedButton(
                                          onPressed: () => _toggleLegalHold(item),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: hasLegalHold ? Colors.orange : Colors.redAccent,
                                            side: BorderSide(color: hasLegalHold ? Colors.orange : Colors.redAccent),
                                          ),
                                          child: Text(hasLegalHold ? 'Release Hold' : 'Impose Legal Hold'),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          onPressed: () => _showUpdateStatusDialog(item),
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                                          child: const Text('Process Request'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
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
