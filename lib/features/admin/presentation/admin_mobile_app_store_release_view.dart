import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminProdMobileAppStoreReleaseView extends StatefulWidget {
  final AdminRepository repository;
  const AdminProdMobileAppStoreReleaseView({super.key, required this.repository});

  @override
  State<AdminProdMobileAppStoreReleaseView> createState() => _AdminProdMobileAppStoreReleaseViewState();
}

class _AdminProdMobileAppStoreReleaseViewState extends State<AdminProdMobileAppStoreReleaseView> {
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
      final res = await widget.repository.fetchMobileAppStoreReleaseDashboard();
      if (!mounted) return;
      if (res != null && (res['success'] == true || res.containsKey('releaseRecords') || res.containsKey('releases'))) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res?['error'] ?? 'Failed to load Mobile App Store Release metrics';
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

  Future<void> _updateRollout(int versionCode, double newPct) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.updateStagedRolloutPercentage(versionCode, newPct, 'admin_mobile_lead');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Staged rollout percentage updated.'),
          backgroundColor: Colors.blue,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production App Store Release Management'),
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
                      _buildReleasesCard(),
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
            Icon(Icons.android, color: Colors.green, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Google Play Store & App Store Production Staged Rollout',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReleasesCard() {
    final records = (_data?['releaseRecords'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Active Production Builds (AAB)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            records.isEmpty
                ? const Text('No active release records.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: records.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = records[idx];
                      final pct = (item['stagedRolloutPct'] as num?)?.toDouble() ?? 20.0;
                      final vCode = item['versionCode'] ?? 24001;
                      return ListTile(
                        leading: const Icon(Icons.phone_android, color: Colors.green),
                        title: Text('${item['appName']} (v${item['versionName']})'),
                        subtitle: Text('Track: ${item['googlePlayTrack']} | Staged Rollout: $pct% | Crash-Free: ${item['crashFreeSessionRatePct']}%'),
                        trailing: OutlinedButton(
                          onPressed: _isActionRunning ? null : () => _updateRollout(vCode, (pct + 30.0).clamp(0.0, 100.0)),
                          child: const Text('Increase Rollout'),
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
