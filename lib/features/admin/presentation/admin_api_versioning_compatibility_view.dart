import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminApiVersioningCompatibilityView extends StatefulWidget {
  final AdminRepository repository;
  const AdminApiVersioningCompatibilityView({super.key, required this.repository});

  @override
  State<AdminApiVersioningCompatibilityView> createState() => _AdminApiVersioningCompatibilityViewState();
}

class _AdminApiVersioningCompatibilityViewState extends State<AdminApiVersioningCompatibilityView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;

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
      final res = await widget.repository.fetchApiVersioningCompatibilityDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('apiVersions')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load API Versioning metrics';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('API Versioning & Sunset Center'),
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
                      _buildApiVersionsCard(),
                      const SizedBox(height: 16),
                      _buildDeprecatedEndpointsCard(),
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
            Icon(Icons.system_update_alt, color: Colors.blue, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'API Versioning, Breaking Changes & Compatibility Registry',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApiVersionsCard() {
    final versions = (_data?['apiVersions'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Registered API Versions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            versions.isEmpty
                ? const Text('No API versions found.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: versions.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = versions[idx];
                      final isActive = item['status'] == 'ACTIVE';
                      return ListTile(
                        leading: Chip(
                          label: Text(item['version'] ?? ''),
                          backgroundColor: isActive ? Colors.green[100] : Colors.amber[100],
                        ),
                        title: Text('Status: ${item['status']} | Active Traffic: ${item['activeClientsPercentage']}%'),
                        subtitle: Text('Released: ${item['releaseDate']} ${item['sunsetDate'] != null ? '| Sunset: ${item['sunsetDate']}' : ''}'),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeprecatedEndpointsCard() {
    final endpoints = (_data?['deprecatedEndpoints'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Deprecated Endpoints Monitoring', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            endpoints.isEmpty
                ? const Text('No deprecated endpoints active.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: endpoints.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = endpoints[idx];
                      return ListTile(
                        leading: const Icon(Icons.warning_amber, color: Colors.amber),
                        title: Text('${item['method']} ${item['path']}'),
                        subtitle: Text('Replacement: ${item['replacementPath']} | Sunset: ${item['sunsetDate']}'),
                        trailing: Text('${item['requestsLast24h']} req/24h', style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
