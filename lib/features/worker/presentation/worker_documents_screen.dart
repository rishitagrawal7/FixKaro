import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import 'worker_kyc_screen.dart';
import '../../../core/services/localization_service.dart';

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

  // Document type names are sent to the server as is; only the label is translated.
  String _typeLabel(String t) => switch (t) {
        'Address Proof' => tr('worker.documents.address_proof'),
        'Bank / Payment Proof' => tr('worker.documents.bank_payment_proof'),
        'Other' => tr('documents.other'),
        _ => t, // Aadhaar, PAN: the same in both languages
      };

  /// The overall KYC status from the server, shown in the person's language (the raw value stays for logic).
  static String _statusLabel(String status) => switch (status.toUpperCase().replaceAll(' ', '_')) {
        'VERIFIED' || 'APPROVED' => tr('documents.status_verified'),
        'PENDING' || 'UNDER_REVIEW' || 'SUBMITTED' => tr('documents.status_pending'),
        'REJECTED' => tr('documents.status_rejected'),
        'NOT_UPLOADED' => tr('documents.not_uploaded'),
        _ => tr('documents.status_not_started'),
      };

  final List<String> _types = ['Aadhaar','PAN','Address Proof','Bank / Payment Proof','Other'];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await WorkerRepository.instance.fetchKycStatus(throwOnError: true);
      if (res != null) {
        _docs = (res['documents'] as List<dynamic>? ?? []).map((e) => (e as Map).map((k,v)=>MapEntry(k.toString(),v))).toList();
        _status = res['overallStatus']?.toString() ?? 'Not Started';
      }
      if (!mounted) return;
      setState(() => _error = null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr('worker.documents.failed_to_load_documents'));
    }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _upload(String type) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const WorkerKycScreen()),
    );
    if (mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.documents.my_documents_verification'))),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: Text(tr('worker.common.retry')))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Overall status
            FixKaroSectionCard(child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(tr('worker.common.verification_status'), style: TextStyle(fontWeight: FontWeight.bold)),
              Chip(label: Text(_statusLabel(_status)), backgroundColor: _status == 'Verified' ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15) : FixKaroTheme.softFawn.withValues(alpha: 0.15)),
            ])),
            const SizedBox(height: 16),
            // Document list
            ..._types.map((t) {
              final doc = _docs.cast<Map<String,dynamic>>().firstWhere((d) => d['documentType']==t, orElse: () => {});
              final status = doc['status']?.toString() ?? 'Not Uploaded';
              final rejected = status == 'REJECTED';
              final approved = status == 'APPROVED';
              return Card(child: ListTile(
                title: Text(_typeLabel(t)),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('worker.common.status_status', {'status': doc.isEmpty ? tr('documents.not_uploaded') : _statusLabel(status)})),
                  if (rejected && doc['rejectionReason'] != null) Text(tr('worker.common.reason_value', {'reason': doc['rejectionReason']}), style: const TextStyle(color: Colors.red, fontSize: 12)),
                ]),
                trailing: ElevatedButton(
                  onPressed: (approved) ? null : () => _upload(t),
                  child: Text((approved) ? tr('documents.approved') : (rejected) ? tr('documents.reupload') : tr('documents.upload')),
                ),
              ));
            }),
            const SizedBox(height: 16),
            // Empty / info
            if (_docs.isEmpty) FixKaroEmptyState(title: tr('worker.documents.no_documents_uploaded'), description: 'Upload Aadhaar, PAN and address proof to get verified.'),
          ])),
    );
  }
}
