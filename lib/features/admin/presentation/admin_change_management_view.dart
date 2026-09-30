import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminChangeManagementView extends StatefulWidget {
  const AdminChangeManagementView({super.key});

  @override
  State<AdminChangeManagementView> createState() => _AdminChangeManagementViewState();
}

class _AdminChangeManagementViewState extends State<AdminChangeManagementView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _changeRequests = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchChangeRequests();
    if (mounted) {
      setState(() {
        _changeRequests = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _showCreateChangeModal() async {
    final titleCtrl = TextEditingController();
    final systemCtrl = TextEditingController(text: 'PRICING');
    String riskLevel = 'MEDIUM';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Submit Admin Change Request'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Change Title')),
              TextField(controller: systemCtrl, decoration: const InputDecoration(labelText: 'Affected System')),
              DropdownButton<String>(
                value: riskLevel,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'LOW', child: Text('LOW Risk')),
                  DropdownMenuItem(value: 'MEDIUM', child: Text('MEDIUM Risk')),
                  DropdownMenuItem(value: 'HIGH', child: Text('HIGH Risk')),
                  DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL Risk')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => riskLevel = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.isNotEmpty) {
                  final success = await _repository.createChangeRequest(
                    title: titleCtrl.text.trim(),
                    affectedSystem: systemCtrl.text.trim(),
                    riskLevel: riskLevel,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (success) _loadData();
                }
              },
              child: const Text('Submit Request'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Change Management Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.playlist_add), onPressed: _showCreateChangeModal, tooltip: 'New Change Request'),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Production Change Governance Pipeline', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _changeRequests.length,
                      itemBuilder: (ctx, idx) {
                        final chg = _changeRequests[idx];
                        final isHighRisk = chg['riskLevel'] == 'HIGH' || chg['riskLevel'] == 'CRITICAL';
                        return Card(
                          child: ListTile(
                            leading: Icon(
                              Icons.published_with_changes,
                              color: isHighRisk ? Colors.red : Colors.blue,
                            ),
                            title: Text(chg['title'] ?? ''),
                            subtitle: Text('System: ${chg['affectedSystem']} | Risk: ${chg['riskLevel']} | Requester: ${chg['requesterId']}'),
                            trailing: Chip(
                              label: Text(chg['status'] ?? 'DRAFT'),
                              backgroundColor: chg['status'] == 'APPROVED' ? Colors.green.shade100 : Colors.orange.shade100,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
