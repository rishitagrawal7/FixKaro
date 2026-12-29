import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';
import 'widgets/admin_pager.dart';

class AdminKycReviewView extends StatefulWidget {
  const AdminKycReviewView({
    super.key,
    this.initialDocs,
  });

  final List<Map<String, dynamic>>? initialDocs;

  @override
  State<AdminKycReviewView> createState() => _AdminKycReviewViewState();
}

class _AdminKycReviewViewState extends State<AdminKycReviewView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _documents = [];
  String? _statusFilter = 'PENDING';

  int _page = 1;

  void _show(String? status) {
    setState(() {
      _statusFilter = status;
      _page = 1;
    });
    _loadQueue();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialDocs != null) {
      _documents = widget.initialDocs!;
      _isLoading = false;
    } else {
      _loadQueue();
    }
  }

  Future<void> _loadQueue() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchKycQueue(status: _statusFilter, page: _page);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _documents = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load KYC review queue.';
        });
      }
    }
  }

  void _showDocumentPreviewModal(Map<String, dynamic> doc) {
    final docId = doc['id']?.toString() ?? '';
    final workerId = doc['workerId']?.toString() ?? 'N/A';
    final docType = doc['documentType']?.toString() ?? 'GOVERNMENT_ID';
    final docNumber = doc['documentNumber']?.toString() ?? '••••••••';
    final status = doc['verificationStatus']?.toString() ?? 'PENDING';
    final documentUrl = doc['documentUrl']?.toString();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 550,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Document Inspection: ${docType.replaceAll('_', ' ')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    FixKaroStatusBadge(label: status, color: status == 'APPROVED' ? FixKaroDesignSystem.successGreen : Colors.amber),
                  ],
                ),
                const Divider(height: 24),

                Text('Document Number: $docNumber', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                Text('Partner UUID: $workerId', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                const SizedBox(height: 16),

                // Visual Document Inspection Lightbox Canvas
                Container(
                  height: 220,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: documentUrl != null && documentUrl.startsWith('http')
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(documentUrl, fit: BoxFit.cover, errorBuilder: (ctx, error, stack) => _buildFallbackPreview(docType, docNumber)),
                        )
                      : _buildFallbackPreview(docType, docNumber),
                ),
                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
                    if (status == 'PENDING') ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: FixKaroDesignSystem.errorRose),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _handleDecision(docId, 'REJECTED');
                        },
                        child: const Text('Reject Document'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _handleDecision(docId, 'VERIFIED');
                        },
                        child: const Text('Approve Document'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackPreview(String docType, String docNumber) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.verified_user_rounded, size: 48, color: Color(0xFF60A5FA)),
        const SizedBox(height: 10),
        Text('Secure Ops Document Record: ${docType.replaceAll('_', ' ')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        const SizedBox(height: 4),
        Text('Verified Ref No: $docNumber', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
      ],
    );
  }

  Future<void> _handleDecision(String docId, String decision) async {
    String? rejectionReason;
    if (decision == 'REJECTED') {
      rejectionReason = await _showRejectionDialog(context);
      if (rejectionReason == null || rejectionReason.trim().isEmpty) return;
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(decision == 'VERIFIED' ? 'Approve Document' : 'Reject Document'),
        content: Text('Confirm mark document as $decision?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: decision == 'VERIFIED' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(decision == 'VERIFIED' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await _repository.verifyKycDocument(
      docId,
      status: decision,
      rejectionReason: rejectionReason,
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Document marked as $decision'),
          backgroundColor: decision == 'VERIFIED' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
        ),
      );
      _loadQueue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_repository.lastKycError == null
              ? 'Failed to update KYC status. Please retry.'
              : 'KYC not updated: ${adminErrorText(_repository.lastKycError!)}'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  Future<String?> _showRejectionDialog(BuildContext context) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rejection Reason Required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Provide a clear reason for rejecting this document:'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: 'e.g., Unclear photograph, Expired expiry date, Mismatch name',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(controller.text.trim());
              }
            },
            child: const Text('Continue Rejection'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter Controls
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Pending Review'),
                        selected: _statusFilter == 'PENDING',
                        onSelected: (val) {
                          if (val) {
                            _show('PENDING');
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Verified'),
                        selected: _statusFilter == 'APPROVED',
                        onSelected: (val) {
                          if (val) {
                            _show('APPROVED');
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Rejected'),
                        selected: _statusFilter == 'REJECTED',
                        onSelected: (val) {
                          if (val) {
                            _show('REJECTED');
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('All Documents'),
                        selected: _statusFilter == null,
                        onSelected: (val) {
                          if (val) {
                            _show(null);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh Queue',
                onPressed: _loadQueue,
              ),
            ],
          ),
        ),

        const Divider(height: 1),

        AdminPager(page: _page, hasNext: _documents.length >= 20, onPage: (p) { _page = p; _loadQueue(); }),

        // Queue List Body
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadQueue, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : _documents.isEmpty
                      ? const Center(
                          child: FixKaroEmptyState(
                            title: 'No Documents in Queue',
                            description: 'All submitted partner KYC verification records have been reviewed.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: _documents.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final doc = _documents[index];
                            final docId = doc['id']?.toString() ?? '';
                            final workerId = doc['workerId']?.toString() ?? 'N/A';
                            final docType = doc['documentType']?.toString() ?? 'GOVERNMENT_ID';
                            final docNumber = doc['documentNumber']?.toString() ?? '••••••••';
                            final status = doc['verificationStatus']?.toString() ?? 'PENDING';
                            final reason = doc['rejectionReason']?.toString();

                            Color statusColor = FixKaroTheme.softFawn;
                            if (status == 'APPROVED') statusColor = FixKaroDesignSystem.successGreen;
                            if (status == 'REJECTED') statusColor = FixKaroDesignSystem.errorRose;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              // Buttons under the details: beside them, a phone had no room for the text
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.badge_rounded, color: statusColor, size: 28),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => _showDocumentPreviewModal(doc),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 10,
                                            runSpacing: 4,
                                            children: [
                                              Text(
                                                docType.replaceAll('_', ' '),
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                              ),
                                              FixKaroStatusBadge(label: status, color: statusColor),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text('Document: $docNumber', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                          Text('Partner ID: $workerId', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                          const SizedBox(height: 4),
                                          const Text('Tap to inspect document file', style: TextStyle(color: Color(0xFF2563EB), fontSize: 11, fontWeight: FontWeight.bold)),
                                          if (reason != null && reason.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text('Rejection Reason: $reason', style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12, fontWeight: FontWeight.w500)),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                                ),
                                  if (status == 'PENDING') ...[
                                    const SizedBox(height: 12),
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: FixKaroDesignSystem.errorRose,
                                            side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                          ),
                                          icon: const Icon(Icons.close_rounded, size: 16),
                                          label: const Text('Reject'),
                                          onPressed: () => _handleDecision(docId, 'REJECTED'),
                                        ),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: FixKaroDesignSystem.successGreen,
                                            foregroundColor: Colors.white,
                                          ),
                                          icon: const Icon(Icons.check_rounded, size: 16),
                                          label: const Text('Approve'),
                                          onPressed: () => _handleDecision(docId, 'VERIFIED'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}
