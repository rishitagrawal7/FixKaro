import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDomainSslGatewayView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDomainSslGatewayView({super.key, required this.repository});

  @override
  State<AdminDomainSslGatewayView> createState() => _AdminDomainSslGatewayViewState();
}

class _AdminDomainSslGatewayViewState extends State<AdminDomainSslGatewayView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchDomainSslGatewayDashboard();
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

    final domains = (_data?['domains'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final routes = (_data?['routes'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Domain, SSL & API Gateway Management'),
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
                    const Icon(Icons.dns, color: Colors.cyanAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PRIMARY DOMAIN: ${_data?['primaryDomain']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('SSL Status: ${_data?['sslHealthStatus']}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        Text('Gateway P95 Latency: ${_data?['gatewayLatencyMsP95']}ms', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Configured Production Domains & Certificates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: domains.length,
              itemBuilder: (context, index) {
                final dom = domains[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.security, color: Colors.green),
                    title: Text(dom['domainName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Issuer: ${dom['sslIssuer']} | Days Left: ${dom['daysUntilExpiry']} | IP: ${dom['dnsResolvedIp']}'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Renewing SSL certificate for ${dom['domainName']}')));
                      },
                      child: const Text('Renew SSL'),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('API Endpoint Routing & Gateway Policy Diagnostics', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: routes.length,
              itemBuilder: (context, index) {
                final route = routes[index];
                return Card(
                  child: ListTile(
                    title: Text('${route['endpoint']} (${route['method']})'),
                    subtitle: Text('Target Cluster: ${route['targetService']} | Rate Limit: ${route['rateLimitMaxRpm']} RPM'),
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
