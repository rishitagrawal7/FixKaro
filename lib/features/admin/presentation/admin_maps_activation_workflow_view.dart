import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminMapsActivationWorkflowView extends StatefulWidget {
  final AdminRepository repository;
  const AdminMapsActivationWorkflowView({super.key, required this.repository});

  @override
  State<AdminMapsActivationWorkflowView> createState() => _AdminMapsActivationWorkflowViewState();
}

class _AdminMapsActivationWorkflowViewState extends State<AdminMapsActivationWorkflowView> {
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
      final res = await widget.repository.fetchMapsActivationDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('providers')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Maps Activation metrics';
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

  Future<void> _testGeocoding() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.testGeocodingEndpoint('Koramangala 5th Block, Bengaluru', 'admin_maps_lead');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Geocoding test passed.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Test failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Maps & Geolocation Activation'),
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
                      _buildProvidersCard(),
                      const SizedBox(height: 16),
                      _buildActionsCard(),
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
            Icon(Icons.map, color: Colors.blue, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Google Maps Platform & MapmyIndia Activation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProvidersCard() {
    final providers = (_data?['providers'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Maps & Distance Matrix Providers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            providers.isEmpty
                ? const Text('No maps providers configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: providers.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = providers[idx];
                      return ListTile(
                        leading: const Icon(Icons.location_on, color: Colors.blue),
                        title: Text(item['providerName'] ?? ''),
                        subtitle: Text('Key: ${item['apiKeyMasked']} | Avg Latency: ${item['averageResponseTimeMs']}ms'),
                        trailing: Chip(
                          label: Text(item['healthStatus'] ?? ''),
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

  Widget _buildActionsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : _testGeocoding,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.pin_drop),
              label: const Text('Test Geocoding & Polygon Boundary'),
            ),
          ],
        ),
      ),
    );
  }
}
