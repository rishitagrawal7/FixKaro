import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDomainDnsSslGoliveView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDomainDnsSslGoliveView({super.key, required this.repository});

  @override
  State<AdminDomainDnsSslGoliveView> createState() => _AdminDomainDnsSslGoliveViewState();
}

class _AdminDomainDnsSslGoliveViewState extends State<AdminDomainDnsSslGoliveView> {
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
      final res = await widget.repository.fetchDomainDnsSslGoliveDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('domains')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Domain & SSL Go-Live metrics';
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

  Future<void> _validateCertificates() async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.validateDomainCertificates('admin_sec_ops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Certificates validated.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Validation failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Domain, DNS & SSL Go-Live'),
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
                      _buildDomainsCard(),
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
            Icon(Icons.https, color: Colors.teal, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Domain DNS Resolution & SSL (TLS 1.3) Certification',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDomainsCard() {
    final domains = (_data?['domains'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Configured Production Domains', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            domains.isEmpty
                ? const Text('No domains configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: domains.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = domains[idx];
                      return ListTile(
                        leading: const Icon(Icons.lock, color: Colors.green),
                        title: Text('${item['domainName']} (${item['targetRole']})'),
                        subtitle: Text('SSL Provider: ${item['sslProvider']} | HTTPS Enforced: ${item['httpsEnforced']}'),
                        trailing: Text('${item['daysRemaining']} days left', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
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
              onPressed: _isActionRunning ? null : _validateCertificates,
              icon: _isActionRunning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.verified_user),
              label: const Text('Validate TLS 1.3 & DNS Records'),
            ),
          ],
        ),
      ),
    );
  }
}
