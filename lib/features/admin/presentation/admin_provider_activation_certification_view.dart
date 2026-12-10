import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminProviderActivationCertificationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminProviderActivationCertificationView({super.key, required this.repository});

  @override
  State<AdminProviderActivationCertificationView> createState() => _AdminProviderActivationCertificationViewState();
}

class _AdminProviderActivationCertificationViewState extends State<AdminProviderActivationCertificationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchProviderActivationDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final providers = (_data?['providers'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Provider Activation & Certification Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.verified, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE PROVIDERS: ${_data?['activeProvidersCount']}/${_data?['totalProvidersCount']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Certified Providers: ${_data?['certifiedProvidersCount']}', style: const TextStyle(color: Colors.white70)),
                        Text('Sandbox Mode Count: ${_data?['sandboxModeCount']}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Configured Provider Connections', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: providers.length,
              itemBuilder: (context, index) {
                final p = providers[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.hub, color: Colors.indigo),
                    title: Text('${p['providerType']}: ${p['providerName']}'),
                    subtitle: Text('Env: ${p['environment']} | Webhook Verified: ${p['webhookVerified']}'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Triggered certification test for ${p['providerName']}')));
                      },
                      child: const Text('Run Test'),
                    ),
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
