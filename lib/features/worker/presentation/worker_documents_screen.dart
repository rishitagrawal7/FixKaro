import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerDocumentsScreen extends StatefulWidget {
  const WorkerDocumentsScreen({super.key});
  @override
  State<WorkerDocumentsScreen> createState() => _WorkerDocumentsScreenState();
}

class _WorkerDocumentsScreenState extends State<WorkerDocumentsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _docs = [];
  String _status = 'Not Started';

  final List<String> _types = ['Aadhaar','PAN','Address Proof','Bank / Payment Proof','Other'];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await WorkerRepository.instance.fetchKycStatus();
      if (res != null) {
        _docs = (res['documents'] as List<dynamic>? ?? []).map((e) => (e as Map).map((k,v)=>MapEntry(k.toString(),v))).toList();
        _status = res['overallStatus']?.toString() ?? 'Not Started';
      }
      setState(() => _error = null);
    } catch (_) { setState(() => _error = 'Failed to load documents.'); }
    finally { setState(() => _loading = false); }
  }

  Future<void> _upload(String type) async {
    setState(() => _loading = true);
    try {
      // Reuse existing KYC submit endpoint; backend handles upload/verification flow
      await WorkerRepository.instance.submitKycDocument(documentType: type, documentNumber: 'uploaded');
      await _load();
    } catch (_) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Upload failed'))); setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Documents / Verification')),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Overall status
            FixKaroSectionCard(child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Verification Status', style: TextStyle(fontWeight: FontWeight.bold)),
              Chip(label: Text(_status), backgroundColor: _status == 'Verified' ? FixKaroDesignSystem.successGreen.withOpacity(0.15) : FixKaroTheme.softFawn.withOpacity(0.15)),
            ])),
            const SizedBox(height: 16),
            // Document list
            ..._types.map((t) {
              final doc = _docs.cast<Map<String,dynamic>>().firstWhere((d) => d['documentType']==t, orElse: () => {});
              final status = doc['status']?.toString() ?? 'Not Uploaded';
              final rejected = status == 'REJECTED';
              final approved = status == 'APPROVED';
              return Card(child: ListTile(
                title: Text(t),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Status: $status'),
                  if (rejected && doc['rejectionReason'] != null) Text('Reason: ${doc['rejectionReason']}', style: const TextStyle(color: Colors.red, fontSize: 12)),
                ]),
                trailing: ElevatedButton(
                  onPressed: (approved) ? null : () => _upload(t),
                  child: Text((approved) ? 'Approved' : (rejected) ? 'Re-upload' : 'Upload'),
                ),
              ));
            }),
            const SizedBox(height: 16),
            // Empty / info
            if (_docs.isEmpty) const FixKaroEmptyState(title: 'No documents uploaded', description: 'Upload Aadhaar, PAN and address proof to get verified.'),
          ])),
    );
  }
}
