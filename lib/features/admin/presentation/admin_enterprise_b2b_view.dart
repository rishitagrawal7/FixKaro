import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminEnterpriseB2bView extends StatefulWidget {
  const AdminEnterpriseB2bView({super.key});

  @override
  State<AdminEnterpriseB2bView> createState() => _AdminEnterpriseB2bViewState();
}

class _AdminEnterpriseB2bViewState extends State<AdminEnterpriseB2bView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _orgs = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchEnterpriseOrganizations();
    setState(() {
      _orgs = res;
      _isLoading = false;
    });
  }

  void _showCreateOrgDialog() {
    final nameCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final contractCtrl = TextEditingController(text: 'RETAINER');
    final creditCtrl = TextEditingController(text: '500000');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Add B2B Enterprise Organization', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Company / Org Name', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: regCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'GSTIN / Reg Number', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Primary Contact Email', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contractCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Contract Type (RETAINER / SLA_PAYG / BULK)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: creditCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Credit Limit (₹)', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: () async {
              if (nameCtrl.text.isEmpty || regCtrl.text.isEmpty || emailCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, decimal: {'Credit Limit': creditCtrl})) return;
              final success = await _repository.createEnterpriseOrganization(
                name: nameCtrl.text.trim(),
                companyRegistrationNumber: regCtrl.text.trim(),
                contactEmail: emailCtrl.text.trim(),
                contractType: contractCtrl.text.trim(),
                creditLimitRupees: double.parse(creditCtrl.text.trim()),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Create Org'),
          ),
        ],
      ),
    );
  }

  void _showAddBranchDialog(Map<String, dynamic> org) {
    final branchNameCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Bengaluru');
    final pinCtrl = TextEditingController(text: '560001');
    final addressCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Add Branch to ${org['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: branchNameCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Branch Name', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cityCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'City', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'PIN Code', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: addressCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Address', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () async {
              if (branchNameCtrl.text.isEmpty) return;
              final success = await _repository.createEnterpriseBranch(
                org['id'],
                branchName: branchNameCtrl.text.trim(),
                city: cityCtrl.text.trim(),
                pinCode: pinCtrl.text.trim(),
                address: addressCtrl.text.trim().isNotEmpty ? addressCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Add Branch'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Enterprise & B2B Operations Platform', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: _showCreateOrgDialog,
            icon: const Icon(Icons.business, size: 16),
            label: const Text('Add Organization'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
          : _orgs.isEmpty
              ? const Center(child: Text('No enterprise organizations registered.', style: TextStyle(color: Colors.white60)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _orgs.length,
                  itemBuilder: (ctx, i) {
                    final org = _orgs[i];
                    final branches = (org['branches'] as List?) ?? [];
                    return Card(
                      color: const Color(0xFF1E293B),
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ExpansionTile(
                        iconColor: Colors.white,
                        collapsedIconColor: Colors.white70,
                        title: Text(
                          '${org['name']} (Reg: ${org['companyRegistrationNumber']})',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Contract: ${org['contractType']} | Credit Limit: ₹${org['creditLimitRupees']} | Contact: ${org['contactEmail']}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        trailing: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                          onPressed: () => _showAddBranchDialog(org),
                          icon: const Icon(Icons.add_location, size: 14),
                          label: const Text('Branch', style: TextStyle(fontSize: 12)),
                        ),
                        children: [
                          if (branches.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('No branches registered yet for this org.', style: TextStyle(color: Colors.white54)),
                            )
                          else
                            ...branches.map((b) => ListTile(
                                  leading: const Icon(Icons.location_on, color: Color(0xFF0EA5E9)),
                                  title: Text(
                                    '${b['branchName']} (${b['city']} - ${b['pinCode']})',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    b['address'] ?? 'No address provided',
                                    style: const TextStyle(color: Colors.white60),
                                  ),
                                )),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
