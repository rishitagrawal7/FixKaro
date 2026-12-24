import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/l10n/status_labels.dart';
import '../../../core/services/localization_service.dart';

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
    } catch (e) { setState(() => _error = tr('worker.verification_summary.failed_to_load_verification')); }
    finally { setState(() => _loading = false); }
  }

  List<Map<String, dynamic>> get _docs => (_data?['documents'] as List<dynamic>? ?? []).map((e) => e as Map<String, dynamic>).toList();

  /// The key of the overall status; [_statusText] puts it into words.
  String _overallStatus() {
    final docs = _docs;
    if (docs.isEmpty) return 'not_started';
    final approved = docs.where((d) => d['status'] == 'APPROVED').length;
    final rejected = docs.where((d) => d['status'] == 'REJECTED').length;
    final pending = docs.where((d) => d['status'] == 'PENDING').length;
    if (rejected > 0 && approved == docs.length - rejected) return 'partial';
    if (rejected > 0) return 'rejected';
    if (pending > 0 && approved == docs.length - pending) return 'partial';
    if (pending > 0) return 'pending';
    if (approved == docs.length) return 'verified';
    return 'not_started';
  }

  static String _statusText(String key) => switch (key) {
        'verified' => tr('documents.status_verified'),
        'rejected' => tr('documents.status_rejected'),
        'partial' => tr('worker.verification_summary.partially_verified'),
        'pending' => tr('worker.verification_summary.documents_pending'),
        _ => tr('documents.status_not_started'),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.verification_summary.verification_summary'))),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: Text(tr('worker.common.retry')))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FixKaroSectionCard(child: Column(children: [
              Text(tr('worker.verification_summary.overall_status'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              Chip(label: Text(_statusText(_overallStatus())), backgroundColor: _overallStatus() == 'verified' ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15) : (_overallStatus() == 'rejected' ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.15) : FixKaroTheme.softFawn.withValues(alpha: 0.15))),
            ])),
            const SizedBox(height: 16),
            if (_docs.isNotEmpty) ...[
              Text(tr('worker.verification_summary.documents'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              ..._docs.map((d) {
                final status = d['status']?.toString() ?? 'NOT_UPLOADED';
                final type = d['documentType']?.toString() ?? d['type']?.toString() ?? tr('worker.verification_summary.document');
                return Card(child: ListTile(
                  title: Text(type),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('worker.common.status_status', {'status': workerStatusLabel(status)})),
                    if (d['rejectionReason'] != null) Text(tr('worker.common.reason_value', {'reason': d['rejectionReason']}), style: const TextStyle(color: Colors.red, fontSize: 12)),
                    if (d['uploadDate'] != null) Text(tr('worker.common.uploaded_value', {'date': d['uploadDate']})),
                  ]),
                  trailing: status == 'REJECTED' ? ElevatedButton(onPressed: () {}, child: Text(tr('worker.verification_summary.re_upload'))) : null,
                ));
              }),
            ] else FixKaroEmptyState(title: tr('worker.verification_summary.no_documents'), description: tr('worker.verification_summary.upload_to_begin')),
          ])),
    );
  }
}
