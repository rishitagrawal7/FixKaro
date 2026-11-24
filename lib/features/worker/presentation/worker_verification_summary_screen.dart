import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerVerificationSummaryScreen extends StatefulWidget {
  const WorkerVerificationSummaryScreen({super.key});
  @override
  State<WorkerVerificationSummaryScreen> createState() => _WorkerVerificationSummaryScreenState();
}

class _WorkerVerificationSummaryScreenState extends State<WorkerVerificationSummaryScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await WorkerRepository.instance.fetchKycStatus();
      if (res != null) {
        _data = (res['documents'] != null) ? res : {'documents': res['data'] ?? []};
      }
      setState(() => _error = null);
    } catch (e) { setState(() => _error = 'Failed to load verification data.'); }
    finally { setState(() => _loading = false); }
  }

  List<Map<String, dynamic>> get _docs => (_data?['documents'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();

  String _overallStatus() {
    final docs = _docs;
    if (docs.isEmpty) return 'Not Started';
    final approved = docs.where((d) => d['status'] == 'APPROVED').length;
    final rejected = docs.where((d) => d['status'] == 'REJECTED').length;
    final pending = docs.where((d) => d['status'] == 'PENDING').length;
    if (rejected > 0 && approved == docs.length - rejected) return 'Partially Verified';
    if (rejected > 0) return 'Rejected / Action Required';
    if (pending > 0 && approved == docs.length - pending) return 'Partially Verified';
    if (pending > 0) return 'Documents Pending';
    if (approved == docs.length) return 'Verified';
    return 'Not Started';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verification Summary')),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FixKaroSectionCard(child: Column(children: [
              const Text('Overall Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              Chip(label: Text(_overallStatus()), backgroundColor: _overallStatus() == 'Verified' ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15) : (_overallStatus().contains('Rejected') ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.15) : FixKaroTheme.softFawn.withValues(alpha: 0.15))),
            ])),
            const SizedBox(height: 16),
            if (_docs.isNotEmpty) ...[
              const Text('Documents', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              ..._docs.map((d) {
                final status = d['status']?.toString() ?? 'NOT_UPLOADED';
                final type = d['documentType']?.toString() ?? d['type']?.toString() ?? 'Document';
                return Card(child: ListTile(
                  title: Text(type),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Status: $status'),
                    if (d['rejectionReason'] != null) Text('Reason: ${d['rejectionReason']}', style: const TextStyle(color: Colors.red, fontSize: 12)),
                    if (d['uploadDate'] != null) Text('Uploaded: ${d['uploadDate']}'),
                  ]),
                  trailing: status == 'REJECTED' ? ElevatedButton(onPressed: () {}, child: const Text('Re-upload')) : null,
                ));
              }),
            ] else const FixKaroEmptyState(title: 'No documents', description: 'Upload documents to begin verification.'),
          ])),
    );
  }
}
