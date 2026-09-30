import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminDocumentVaultView extends StatefulWidget {
  const AdminDocumentVaultView({super.key});

  @override
  State<AdminDocumentVaultView> createState() => _AdminDocumentVaultViewState();
}

class _AdminDocumentVaultViewState extends State<AdminDocumentVaultView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _accessLogs = [];
  int _selectedTab = 0; // 0: Documents, 1: Access Audit Logs

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchAdminDocuments(),
        _repository.fetchDocumentAccessLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _documents = results[0];
        _accessLogs = results[1];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load document vault telemetry.';
        });
      }
    }
  }

  Future<void> _showDocumentDetail(String id) async {
    final doc = await _repository.fetchAdminDocumentDetail(id);
    if (!mounted || doc == null) return;

    final versions = (doc['versions'] as List? ?? []).map((v) => v as Map<String, dynamic>).toList();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Document Detail: ${doc['filename']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Entity: ${doc['linkedEntityType']} (${doc['linkedEntityId']})'),
            Text('Type: ${doc['docType']} • Current Version: v${doc['currentVersion']}'),
            const SizedBox(height: 12),
            const Text('Version History:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            ...versions.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('v${v['version']} — ${v['filename']} (${v['uploadedAt']?.toString().split('T')[0]})'),
            )),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _openAttachEvidenceModal() async {
    final entityTypeCtrl = TextEditingController(text: 'DISPUTE');
    final entityIdCtrl = TextEditingController(text: 'dsp_901');
    final filenameCtrl = TextEditingController(text: 'evidence_inspection_photo.jpg');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Attach Evidence Document'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: entityTypeCtrl, decoration: const InputDecoration(labelText: 'Linked Entity Type (e.g. DISPUTE, WORKER)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: entityIdCtrl, decoration: const InputDecoration(labelText: 'Linked Entity ID', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: filenameCtrl, decoration: const InputDecoration(labelText: 'Filename', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () async {
              if (filenameCtrl.text.isEmpty) return;
              final ok = await _repository.attachEvidence(
                linkedEntityType: entityTypeCtrl.text.trim(),
                linkedEntityId: entityIdCtrl.text.trim(),
                filename: filenameCtrl.text.trim(),
              );
              if (ctx.mounted && ok) {
                Navigator.of(ctx).pop();
                _loadData();
              }
            },
            child: const Text('Attach Evidence'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Admin Document & Evidence Vault', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Centralized document repository, multi-version tracking & security access logging', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Attach Evidence'),
              onPressed: _openAttachEvidenceModal,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Row(
          children: [
            ChoiceChip(
              label: Text('Documents (${_documents.length})'),
              selected: _selectedTab == 0,
              onSelected: (sel) => setState(() => _selectedTab = 0),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: Text('Access Audit Logs (${_accessLogs.length})'),
              selected: _selectedTab == 1,
              onSelected: (sel) => setState(() => _selectedTab = 1),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (_selectedTab == 0) ...[
          _documents.isEmpty
              ? const FixKaroEmptyState(title: 'No Documents', description: 'No documents in vault.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _documents.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final doc = _documents[idx];
                    final name = doc['filename']?.toString() ?? '';
                    final entityType = doc['linkedEntityType']?.toString() ?? '';
                    final entityId = doc['linkedEntityId']?.toString() ?? '';
                    final docType = doc['docType']?.toString() ?? '';
                    final ver = doc['currentVersion'] ?? 1;
                    final isRestricted = doc['restricted'] == true;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.folder_shared_rounded, color: Color(0xFF60A5FA), size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: 'v$ver', color: FixKaroDesignSystem.successGreen),
                                    if (isRestricted) ...[
                                      const SizedBox(width: 8),
                                      const FixKaroStatusBadge(label: 'RESTRICTED', color: FixKaroDesignSystem.errorRose),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('Entity: $entityType (#$entityId) • Type: $docType', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), foregroundColor: Colors.white),
                            onPressed: () => _showDocumentDetail(doc['id']?.toString() ?? ''),
                            child: const Text('View & Versions'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ] else ...[
          _accessLogs.isEmpty
              ? const FixKaroEmptyState(title: 'No Logs', description: 'No access logs recorded.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _accessLogs.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final log = _accessLogs[idx];
                    final actor = log['actorName']?.toString() ?? '';
                    final type = log['accessType']?.toString() ?? '';
                    final time = log['timestamp']?.toString().split('T')[0] ?? '';

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.security_rounded, color: Colors.amber, size: 22),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text('Actor: $actor • Access Type: $type', style: const TextStyle(color: Colors.white, fontSize: 13)),
                          ),
                          Text(time, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ],
      ],
    );
  }
}
