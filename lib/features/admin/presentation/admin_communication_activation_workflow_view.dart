import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminCommunicationActivationWorkflowView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCommunicationActivationWorkflowView({super.key, required this.repository});

  @override
  State<AdminCommunicationActivationWorkflowView> createState() => _AdminCommunicationActivationWorkflowViewState();
}

class _AdminCommunicationActivationWorkflowViewState extends State<AdminCommunicationActivationWorkflowView> {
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
      final res = await widget.repository.fetchCommunicationActivationDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('providers')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Communication Activation metrics';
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

  Future<void> _testChannel(String channel) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.testCommunicationChannel(channel, 'admin_comm_lead');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Channel test passed.'),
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
        title: const Text('Production SMS & WhatsApp Activation'),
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
            Icon(Icons.chat, color: Colors.green, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Exotel SMS (DLT) & WhatsApp Business API',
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
            const Text('Communication Providers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            providers.isEmpty
                ? const Text('No providers configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: providers.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = providers[idx];
                      return ListTile(
                        leading: Icon(
                          item['channel'] == 'WHATSAPP' ? Icons.message : Icons.sms,
                          color: Colors.green,
                        ),
                        title: Text('${item['providerName']} (${item['channel']})'),
                        subtitle: Text('Sender ID: ${item['senderIdConfigured']} | DLT Approved: ${item['dltSenderIdApproved']}'),
                        trailing: Text('${item['deliveryRate24hPct']}% Delivery', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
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
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : () => _testChannel('SMS'),
              icon: const Icon(Icons.sms),
              label: const Text('Test SMS DLT Dispatch'),
            ),
            OutlinedButton.icon(
              onPressed: _isActionRunning ? null : () => _testChannel('WHATSAPP'),
              icon: const Icon(Icons.message),
              label: const Text('Test WhatsApp Template Dispatch'),
            ),
          ],
        ),
      ),
    );
  }
}
