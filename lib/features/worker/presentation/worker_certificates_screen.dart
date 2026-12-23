import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerCertificatesScreen extends StatefulWidget {
  const WorkerCertificatesScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerCertificatesScreen> createState() =>
      _WorkerCertificatesScreenState();
}

class _WorkerCertificatesScreenState extends State<WorkerCertificatesScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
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
      builder: (ctx) {
        var saving = false;
        String? error;
        return StatefulBuilder(builder: (ctx, setSheetState) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('worker.certificates.add_trade_certificate'),
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: titleController,
              decoration: InputDecoration(
                labelText: tr('worker.certificates.certificate_license_title'),
                hintText: tr('worker.certificates.e_g_master_electrician'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: authorityController,
              decoration: InputDecoration(
                labelText: tr('worker.certificates.issuing_authority'),
                hintText: tr('worker.certificates.e_g_national_skill'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: certNumController,
              decoration: InputDecoration(
                labelText: tr('worker.certificates.certificate_reg_number'),
                hintText: tr('worker.certificates.e_g_nsdc_2024'),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(error!, key: const Key('worker_certificate_error'),
                  style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('worker_certificate_submit'),
                onPressed: saving
                    ? null
                    : () async {
                        if (titleController.text.trim().isEmpty) {
                          setSheetState(() => error = tr('form.fill_certificate_title'));
                          return;
                        }
                        setSheetState(() {
                          saving = true;
                          error = null;
                        });
                        // Close only once saved: offline, the sheet stays open with what was typed
                        Map<String, dynamic>? saved;
                        try {
                          saved = await _repository.createCertificate({
                            'title': titleController.text.trim(),
                            'issuingAuthority': authorityController.text.trim(),
                            'certificateNumber': certNumController.text.trim(),
                          });
                        } catch (_) {
                          saved = null;
                        }
                        if (!ctx.mounted) return;
                        if (saved == null) {
                          setSheetState(() {
                            saving = false;
                            error = tr('certificate.not_saved');
                          });
                          return;
                        }
                        Navigator.of(ctx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('certificate.saved'))));
                        _loadCertificates();
                      },
                child: saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(tr('worker.certificates.submit_for_verification')),
              ),
            ),
          ],
        ),
        ),
      ));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.certificates.trade_certificates_licenses')),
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
                        FixKaroEmptyState(
                          title: tr('worker.certificates.no_certificates_added'),
                          description: tr('worker.certificates.add_your_trade_certificates'),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: Text(tr('worker.certificates.add_certificate')),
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
                        subtitle: Text(tr('worker.common.pair_dot', {'a': c['issuingAuthority'] ?? '', 'b': c['certificateNumber'] ?? ''})),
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
