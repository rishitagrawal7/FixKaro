import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminDataImportView extends StatefulWidget {
  const AdminDataImportView({super.key});

  @override
  State<AdminDataImportView> createState() => _AdminDataImportViewState();
}

class _AdminDataImportViewState extends State<AdminDataImportView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _importJobs = [];
  Map<String, dynamic>? _previewResult;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final jobs = await _repository.fetchImportJobs();
    if (mounted) {
      setState(() {
        _importJobs = jobs;
        _isLoading = false;
      });
    }
  }

  Future<void> _runDryRunPreview() async {
    final mockRows = [
      {'fullName': 'Rohan Das', 'email': 'rohan@example.com', 'phone': '+919811001199'},
      {'fullName': 'Anita Roy', 'email': 'anita@example.com', 'phone': '+919811002288'},
      {'fullName': '', 'email': '', 'phone': ''}, // invalid row
    ];

    final result = await _repository.previewDataImport('CUSTOMERS', mockRows);
    if (mounted && result != null) {
      setState(() => _previewResult = result);
    }
  }

  Future<void> _executeImport() async {
    final mockRows = [
      {'fullName': 'Rohan Das', 'email': 'rohan@example.com', 'phone': '+919811001199'},
      {'fullName': 'Anita Roy', 'email': 'anita@example.com', 'phone': '+919811002288'},
    ];

    final success = await _repository.executeDataImport('CUSTOMERS', mockRows);
    if (success) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Import executed successfully! Tagged with Import Job ID.')));
      }
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Import & Migration Center'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData)],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Execute Safe Data Import Job', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('Upload CSV / XLSX dataset for Customers, Workers, or Services with full dry-run validation.'),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              ElevatedButton.icon(
                                icon: const Icon(Icons.fact_check),
                                label: const Text('Run Dry-Run Validation'),
                                onPressed: _runDryRunPreview,
                              ),
                              const SizedBox(width: 12),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.file_upload),
                                label: const Text('Execute Import'),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                onPressed: _executeImport,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_previewResult != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      color: Colors.blue.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Dry-Run Validation Result', style: TextStyle(fontWeight: FontWeight.bold)),
                            Text('Total Rows: ${_previewResult!['totalRows']} | Valid: ${_previewResult!['validRows']} | Invalid: ${_previewResult!['invalidRows']}'),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  const Text('Import History & Audit Log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _importJobs.length,
                    itemBuilder: (ctx, idx) {
                      final job = _importJobs[idx];
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.history_edu),
                          title: Text('Dataset: ${job['datasetType']} (ID: ${job['id']})'),
                          subtitle: Text('Imported: ${job['importedRows']} rows | Uploaded by: ${job['uploadedBy']}'),
                          trailing: Chip(label: Text(job['status'] ?? 'COMPLETED'), backgroundColor: Colors.green.shade100),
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
