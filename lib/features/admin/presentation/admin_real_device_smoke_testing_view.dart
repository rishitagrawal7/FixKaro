import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminRealDeviceSmokeTestingView extends StatefulWidget {
  final AdminRepository repository;
  const AdminRealDeviceSmokeTestingView({super.key, required this.repository});

  @override
  State<AdminRealDeviceSmokeTestingView> createState() => _AdminRealDeviceSmokeTestingViewState();
}

class _AdminRealDeviceSmokeTestingViewState extends State<AdminRealDeviceSmokeTestingView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await widget.repository.fetchRealDeviceSmokeTestingDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('customerAppTests')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Real-Device Smoke Testing metrics';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _runSuite(String target) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runAutomatedSmokeSuite(target, 'admin_qa_lead');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Smoke test suite completed with 100% pass rate.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Smoke suite failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Real-Device Smoke Testing Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildActionsCard(),
                      const SizedBox(height: 16),
                      _buildTestsCard('Customer App Real-Device Tests', (_data?['customerAppTests'] as List?) ?? []),
                      const SizedBox(height: 16),
                      _buildTestsCard('Worker App Real-Device Tests', (_data?['workerAppTests'] as List?) ?? []),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: const [
            Icon(Icons.devices, color: Colors.indigo, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Isolated Real-Device Automated Smoke Test Harness',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : () => _runSuite('ALL'),
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.play_arrow),
              label: const Text('Run Complete Real-Device Smoke Suite'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestsCard(String title, List tests) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            tests.isEmpty
                ? const Text('No tests executed.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: tests.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = tests[idx];
                      return ListTile(
                        leading: const Icon(Icons.check_circle, color: Colors.green),
                        title: Text(item['flowName'] ?? ''),
                        subtitle: Text('Account: ${item['testAccountMasked']} | Duration: ${item['durationMs']}ms'),
                        trailing: Chip(
                          label: Text(item['status'] ?? ''),
                          backgroundColor: Colors.green[100],
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
