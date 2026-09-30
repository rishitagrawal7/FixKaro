import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerCertificatesScreen extends StatefulWidget {
  const WorkerCertificatesScreen({super.key});

  @override
  State<WorkerCertificatesScreen> createState() =>
      _WorkerCertificatesScreenState();
}

class _WorkerCertificatesScreenState extends State<WorkerCertificatesScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  List<Map<String, dynamic>> _certificates = [];

  @override
  void initState() {
    super.initState();
    _loadCertificates();
  }

  Future<void> _loadCertificates() async {
    setState(() => _isLoading = true);
    try {
      _certificates = await _repository.fetchCertificates();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _showAddCertificateSheet() {
    final titleController = TextEditingController();
    final authorityController = TextEditingController();
    final certNumController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add Trade Certificate',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: titleController,
              decoration: const InputDecoration(
                labelText: 'Certificate / License Title',
                hintText: 'e.g. Master Electrician License',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: authorityController,
              decoration: const InputDecoration(
                labelText: 'Issuing Authority',
                hintText: 'e.g. National Skill Development Corp',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: certNumController,
              decoration: const InputDecoration(
                labelText: 'Certificate / Reg. Number',
                hintText: 'e.g. NSDC-2024-8891',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  if (titleController.text.trim().isEmpty) return;
                  Navigator.of(ctx).pop();
                  await _repository.createCertificate({
                    'title': titleController.text.trim(),
                    'issuingAuthority': authorityController.text.trim(),
                    'certificateNumber': certNumController.text.trim(),
                  });
                  _loadCertificates();
                },
                child: const Text('Submit for Verification'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trade Certificates & Licenses'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: _showAddCertificateSheet,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _certificates.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const FixKaroEmptyState(
                          title: 'No certificates added',
                          description: 'Add your trade certificates or professional licenses to boost customer trust and job allocation.',
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add Certificate'),
                          onPressed: _showAddCertificateSheet,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _certificates.length,
                  itemBuilder: (ctx, i) {
                    final c = _certificates[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: const Icon(Icons.verified_rounded, color: FixKaroTheme.softFawn),
                        title: Text(c['title'] ?? 'Trade Certificate'),
                        subtitle: Text('${c['issuingAuthority'] ?? ''} • ${c['certificateNumber'] ?? ''}'),
                        trailing: Chip(
                          label: Text(
                            c['verificationStatus'] ?? 'PENDING',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
