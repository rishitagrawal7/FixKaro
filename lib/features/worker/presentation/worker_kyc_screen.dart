import 'dart:io';
import 'dart:typed_data';
import '../services/worker_photo_service.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import 'widgets/worker_consent.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/network/user_message.dart';

/// The server sends an overall status and every document; this screen shows the newest one.
/// It used to look for fields the server never sends, so a rejected worker saw "not submitted"
/// and never the reason.
@visibleForTesting
Map<String, dynamic>? kycScreenStatus(Map<String, dynamic>? data) {
  if (data == null || !data.containsKey('overallStatus')) return data;
  final overall = data['overallStatus']?.toString();
  final documents = (data['documents'] as List? ?? []).whereType<Map>();
  final newest = documents.isEmpty ? null : documents.first;
  final number = newest?['documentNumber']?.toString() ?? '';
  return {
    'verificationStatus': overall == 'APPROVED' ? 'VERIFIED' : overall,
    if (overall == 'REJECTED') 'rejectionReason': newest?['rejectionReason'],
    if (number.isNotEmpty) 'documentNumber': number.length <= 4 ? number : '••••${number.substring(number.length - 4)}',
    'expiresAt': newest?['expiresAt'],
  };
}

class WorkerKycScreen extends StatefulWidget {
  const WorkerKycScreen({
    super.key,
    this.initialKycStatus,
    this.repository,
    this.pickDocumentImage,
    this.prepareDocumentImage,
  });

  final Map<String, dynamic>? initialKycStatus;
  final WorkerRepository? repository;
  final Future<XFile?> Function(ImageSource)? pickDocumentImage;
  final Future<Uint8List> Function(XFile)? prepareDocumentImage;

  @override
  State<WorkerKycScreen> createState() => _WorkerKycScreenState();
}

class _WorkerKycScreenState extends State<WorkerKycScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  final TextEditingController _docNumberController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _statusUnavailable = false;
  bool _isSubmitting = false;
  bool _isUploading = false;
  // PJ-23: no ID photo before the worker agrees (remembered once given)
  bool _consent = WorkerConsent.idConsentGiven;
  String _selectedDocType = 'AADHAAR';
  Map<String, dynamic>? _kycStatusData;

  XFile? _docImageFile;
  String? _uploadedDocUrl;
  String? _uploadError;

  @override
  void initState() {
    super.initState();
    if (widget.initialKycStatus != null) {
      _kycStatusData = Map<String, dynamic>.from(widget.initialKycStatus!);
    } else {
      _loadKycStatus();
    }
  }

  @override
  void dispose() {
    _docNumberController.dispose();
    super.dispose();
  }

  Future<void> _loadKycStatus() async {
    setState(() => _isLoading = true);
    try {
      final data = kycScreenStatus(await _repository.fetchKycStatus(throwOnError: true));
      if (!mounted) return;
      setState(() {
        _kycStatusData = data;
        _statusUnavailable = !const {'NOT_SUBMITTED', 'PENDING', 'REJECTED', 'VERIFIED'}
            .contains(data?['verificationStatus']);
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusUnavailable = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDocumentImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? file;
    try {
      file = await (widget.pickDocumentImage?.call(source) ?? picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      ));
    } catch (_) {
      // Permission refused, or the camera/gallery failed
      if (mounted) setState(() => _uploadError = tr('err_photo_unreadable'));
      return;
    }
    if (file == null || !mounted || !_consent) return;

    setState(() {
      _docImageFile = file;
      _uploadedDocUrl = null;
    });
    await _uploadDocumentImage();
  }

  Future<void> _uploadDocumentImage() async {
    final file = _docImageFile;
    if (file == null || _isUploading || !_consent) return;
    setState(() {
      _uploadError = null;
      _isUploading = true;
    });

    try {
      final bytes = await (widget.prepareDocumentImage?.call(file) ??
          WorkerPhotoService.bytesForUpload(file, kind: 'kyc'));
      if (!mounted) return;
      if (!_consent) {
        setState(() => _isUploading = false);
        return;
      }
      final url = await _repository.api.uploadFile('kyc', bytes);

      if (mounted) {
        setState(() {
          _uploadedDocUrl = url;
          _isUploading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploadedDocUrl = null;
          _isUploading = false;
          _uploadError = userMessage(e, fallbackKey: 'worker.kyc.upload_failed_please_retry');
        });
      }
    }
  }

  void _showSourcePicker() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: Text(tr('worker.common.take_photo')),
              onTap: () {
                Navigator.pop(context);
                _pickDocumentImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(tr('worker.common.choose_from_gallery')),
              onTap: () {
                Navigator.pop(context);
                _pickDocumentImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_uploadedDocUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.kyc.please_attach_a_photo')),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await _repository.submitKycDocument(
        documentType: _selectedDocType,
        documentNumber: _docNumberController.text.trim(),
        documentUrl: _uploadedDocUrl,
      );

      if (!mounted) return;

      if (res != null) {
        _docNumberController.clear();
        setState(() {
          _docImageFile = null;
          _uploadedDocUrl = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.kyc.kyc_document_submitted_for')),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadKycStatus();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.kyc.failed_to_submit_kyc')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.kyc.network_error_submitting_document')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _kycStatusData?['verificationStatus'] ?? _kycStatusData?['status'] ?? 'NOT_SUBMITTED';
    final isVerified = status == 'VERIFIED';
    final isPending = status == 'PENDING';
    final isRejected = status == 'REJECTED';
    final rejectionReason = _kycStatusData?['rejectionReason'] as String?;
    final maskedNumber = _kycStatusData?['documentNumber'] as String?;
    final expiresAtRaw = _kycStatusData?['expiresAt']?.toString();
    final expiresAt = expiresAtRaw != null ? DateTime.tryParse(expiresAtRaw) : null;
    final isExpiringSoon = expiresAt != null && expiresAt.difference(DateTime.now()).inDays <= 30;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.kyc.partner_identity_kyc')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _statusUnavailable
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('worker.kyc.status_unavailable'), textAlign: TextAlign.center),
                      TextButton(onPressed: _loadKycStatus, child: Text(tr('worker.common.retry'))),
                    ],
                  ),
                )
              : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isExpiringSoon)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.warningAmber),
                      ),
                      child: Text(
                        expiresAt.isBefore(DateTime.now())
                            ? tr('worker.kyc.kyc_document_expired_please')
                            : tr('worker.kyc.expiring_soon', {'date': expiresAt.toIso8601String().split('T').first}),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  // Status Banner Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isVerified
                                  ? Icons.verified_user_rounded
                                  : isPending
                                      ? Icons.hourglass_top_rounded
                                      : isRejected
                                          ? Icons.error_outline_rounded
                                          : Icons.badge_outlined,
                              color: isVerified
                                  ? FixKaroDesignSystem.successGreen
                                  : isPending
                                      ? FixKaroDesignSystem.warningAmber
                                      : isRejected
                                          ? FixKaroDesignSystem.errorRose
                                          : FixKaroTheme.softFawn,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('worker.common.verification_status'),
                                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                  ),
                                  Text(
                                    tr('worker.kyc.status_${const {'VERIFIED', 'PENDING', 'REJECTED'}.contains(status) ? status.toString().toLowerCase() : 'not_submitted'}'),
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: isVerified
                                          ? FixKaroDesignSystem.successGreen
                                          : isPending
                                              ? FixKaroDesignSystem.warningAmber
                                              : isRejected
                                                  ? FixKaroDesignSystem.errorRose
                                                  : FixKaroTheme.carbonBlack,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (maskedNumber != null && maskedNumber.isNotEmpty) ...[
                          const Divider(height: 24),
                          Text(
                            tr('worker.kyc.active_id_maskednumber', {'maskedNumber': maskedNumber}),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ],
                        if (isRejected && rejectionReason != null && rejectionReason.isNotEmpty) ...[
                          const Divider(height: 24),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.info_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    tr('worker.kyc.rejection_reason_rejectionreason', {'rejectionReason': rejectionReason}),
                                    style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  if (isVerified)
                    FixKaroSectionCard(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 48, color: FixKaroDesignSystem.successGreen),
                          SizedBox(height: 12),
                          Text(
                            tr('worker.kyc.kyc_document_verified'),
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 6),
                          Text(
                            tr('worker.kyc.your_identity_documents_have'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                          ),
                        ],
                      ),
                    )
                  else if (isPending)
                    FixKaroSectionCard(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.access_time_rounded, size: 48, color: FixKaroDesignSystem.warningAmber),
                          SizedBox(height: 12),
                          Text(
                            tr('worker.kyc.verification_under_review'),
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 6),
                          Text(
                            tr('worker.kyc.your_document_is_currently'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Text(
                      isRejected ? tr('worker.kyc.resubmit_verification_document') : tr('worker.kyc.submit_identity_document'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    FixKaroSectionCard(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: _selectedDocType,
                              decoration: InputDecoration(labelText: tr('worker.kyc.document_type')),
                              items: [
                                DropdownMenuItem(value: 'AADHAAR', child: Text(tr('worker.kyc.aadhaar_card'))),
                                DropdownMenuItem(value: 'PAN', child: Text(tr('worker.kyc.pan_card'))),
                                DropdownMenuItem(value: 'DRIVING_LICENSE', child: Text(tr('worker.kyc.driving_license'))),
                                DropdownMenuItem(value: 'VOTER_ID', child: Text(tr('worker.kyc.voter_id'))),
                              ],
                              onChanged: (val) => setState(() => _selectedDocType = val ?? 'AADHAAR'),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _docNumberController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: InputDecoration(
                                labelText: tr('worker.kyc.document_number'),
                                hintText: _selectedDocType == 'AADHAAR'
                                    ? tr('worker.kyc.aadhaar_hint')
                                    : _selectedDocType == 'PAN'
                                        ? tr('worker.kyc.pan_hint')
                                        : tr('worker.kyc.valid_document_registration_number'),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) return tr('worker.kyc.document_number_is_required');
                                if (_selectedDocType == 'AADHAAR' && val.replaceAll(RegExp(r'\D'), '').length != 12) {
                                  return tr('worker.kyc.aadhaar_must_be_12');
                                }
                                if (_selectedDocType == 'PAN' && val.trim().length != 10) {
                                  return tr('worker.kyc.pan_card_must_be');
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 18),

                            // Document photo upload
                            Text(
                              tr('worker.kyc.document_photo'),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tr('worker.kyc.capture_or_upload_a'),
                              style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                            ),
                            const SizedBox(height: 10),

                            if (_docImageFile != null) ...[
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image(
                                      // In a browser the picked file is a blob address, not a path
                                      image: ResizeImage.resizeIfNeeded(800, null, kIsWeb ? NetworkImage(_docImageFile!.path) : FileImage(File(_docImageFile!.path)) as ImageProvider),
                                      height: 140,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  if (_isUploading)
                                    Container(
                                      height: 140,
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: Colors.black45,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                          SizedBox(height: 8),
                                          Text(tr('worker.common.uploading'), style: TextStyle(color: Colors.white, fontSize: 12)),
                                        ],
                                      ),
                                    )
                                  else if (_uploadedDocUrl != null)
                                    Positioned(
                                      top: 8,
                                      right: 8,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: FixKaroDesignSystem.successGreen,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.check, color: Colors.white, size: 16),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],

                            if (_uploadError != null) ...[
                              Text(
                                _uploadError!,
                                style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                              ),
                              const SizedBox(height: 6),
                            ],
                            if (_docImageFile != null && _uploadedDocUrl == null && !_isUploading)
                              TextButton(
                                onPressed: _consent ? _uploadDocumentImage : null,
                                child: Text(tr('worker.common.retry')),
                              ),

                            WorkerIdConsentTile(
                              value: _consent,
                              onChanged: (v) {
                                setState(() => _consent = v);
                                v ? WorkerConsent.recordIdConsent() : WorkerConsent.clearIdConsent();
                              },
                            ),
                            OutlinedButton.icon(
                              key: const Key('kyc_add_photo'),
                              icon: Icon(
                                _uploadedDocUrl != null ? Icons.check_circle_outline : Icons.add_a_photo_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _isUploading
                                    ? tr('worker.common.uploading')
                                    : _uploadedDocUrl != null
                                        ? tr('worker.kyc.change_document_photo')
                                        : tr('worker.kyc.add_document_photo'),
                              ),
                              onPressed: (_isUploading || !_consent) ? null : _showSourcePicker,
                            ),

                            const SizedBox(height: 18),
                            ElevatedButton(
                              onPressed: (_isSubmitting || _isUploading || !_consent) ? null : _handleSubmit,
                              child: _isSubmitting
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Text(isRejected ? tr('worker.kyc.resubmit_document') : tr('worker.kyc.submit_for_verification')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
