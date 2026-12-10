import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminExternalPartnerView extends StatefulWidget {
  const AdminExternalPartnerView({super.key});

  @override
  State<AdminExternalPartnerView> createState() => _AdminExternalPartnerViewState();
}

class _AdminExternalPartnerViewState extends State<AdminExternalPartnerView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _partners = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchExternalPartners();
    if (mounted) {
      setState(() {
        _partners = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _showRegisterPartnerModal() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Onboard External Vendor / Partner'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Business / Legal Name')),
            TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Contact Email')),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact Phone')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty && emailCtrl.text.isNotEmpty) {
                final success = await _repository.createExternalPartner(
                  legalName: nameCtrl.text.trim(),
                  contactEmail: emailCtrl.text.trim(),
                  contactPhone: phoneCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (success) _loadData();
              }
            },
            child: const Text('Register Partner'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('External Service Partner Network Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(icon: const Icon(Icons.handshake), onPressed: _showRegisterPartnerModal, tooltip: 'Onboard Partner'),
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
                    const Text('Approved External Partners & Vendors', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _partners.length,
                      itemBuilder: (ctx, idx) {
                        final p = _partners[idx];
                        final metrics = p['metrics'] as Map<String, dynamic>? ?? {};
                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.business)),
                            title: Text(p['legalName'] ?? ''),
                            subtitle: Text('Type: ${p['partnerType']} | Stage: ${p['onboardingStage']} | Completed: ${metrics['jobsCompleted']} jobs'),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('Rating: ${metrics['rating'] ?? 5.0} ★', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                                Text('Settled: ₹${metrics['totalSettledRupees'] ?? 0}', style: const TextStyle(fontSize: 12)),
                              ],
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
