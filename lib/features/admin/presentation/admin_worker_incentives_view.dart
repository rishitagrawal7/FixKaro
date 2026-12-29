import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminWorkerIncentivesView extends StatefulWidget {
  const AdminWorkerIncentivesView({super.key});

  @override
  State<AdminWorkerIncentivesView> createState() => _AdminWorkerIncentivesViewState();
}

class _AdminWorkerIncentivesViewState extends State<AdminWorkerIncentivesView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _programs = [];
  List<Map<String, dynamic>> _workerProgress = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final programs = await _repository.fetchIncentivePrograms();
    final progress = await _repository.fetchWorkerIncentiveProgress();

    if (mounted) {
      setState(() {
        _programs = programs;
        _workerProgress = progress;
        _isLoading = false;
      });
    }
  }

  Future<void> _showCreateProgramModal() async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '15');
    final rewardCtrl = TextEditingController(text: '2000');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Worker Incentive Program'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Program Name')),
            TextField(controller: targetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target Jobs Count')),
            TextField(controller: rewardCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Reward Amount (₹)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty) {
                if (!adminNumbersOk(context, whole: {'Target Jobs Count': targetCtrl}, decimal: {'Reward Amount': rewardCtrl})) return;
                final created = await runAdminAction(
                  ctx,
                  () => _repository.createIncentiveProgram(
                    programName: nameCtrl.text.trim(),
                    targetJobs: int.parse(targetCtrl.text.trim()),
                    rewardRupees: num.parse(rewardCtrl.text.trim()),
                  ),
                  failure: 'Program not created',
                );
                if (!created) return;
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) _loadData();
              }
            },
            child: const Text('Create Program'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Incentive & Performance Program'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.stars), onPressed: _showCreateProgramModal, tooltip: 'Create Program'),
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
                    const Text('Active Incentive Schemes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildProgramsList(),
                    const SizedBox(height: 24),
                    const Text('Worker Target Progress & Rewards', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildWorkerProgressList(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildProgramsList() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _programs.length,
      itemBuilder: (ctx, idx) {
        final p = _programs[idx];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.emoji_events, color: Colors.amber),
            title: Text(p['programName'] ?? ''),
            subtitle: Text('Target: ${p['targetJobs']} jobs | Reward: ₹${p['rewardRupees']} | City: ${p['city']}'),
            trailing: Chip(label: Text(p['status'] ?? 'ACTIVE'), backgroundColor: Colors.green.shade100),
          ),
        );
      },
    );
  }

  Widget _buildWorkerProgressList() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _workerProgress.length,
      itemBuilder: (ctx, idx) {
        final wp = _workerProgress[idx];
        final isQualified = wp['isQualified'] == true;
        final status = wp['incentiveStatus'] ?? 'PENDING';

        return Card(
          child: ListTile(
            title: Text(wp['workerName'] ?? ''),
            subtitle: Text('Progress: ${wp['currentProgress']}/${wp['targetJobs']} jobs (${wp['progressPct']}%)'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isQualified && status == 'PENDING')
                  ElevatedButton(
                    onPressed: () async {
                      await runAdminAction(
                        context,
                        () => _repository.approveWorkerIncentiveReward(wp['id']),
                        failure: 'Reward not approved',
                        success: 'Marked approved. The server does not save or pay this reward yet.',
                      );
                      if (mounted) _loadData();
                    },
                    child: const Text('Approve Reward'),
                  )
                else
                  Chip(
                    label: Text(status),
                    backgroundColor: status == 'APPROVED' ? Colors.green.shade100 : Colors.grey.shade200,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
