import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerKycScreen extends StatefulWidget {
  const WorkerKycScreen({super.key, this.initialKycStatus});

  final Map<String, dynamic>? initialKycStatus;

  @override
  State<WorkerKycScreen> createState() => _WorkerKycScreenState();
}

class _WorkerKycScreenState extends State<WorkerKycScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  final TextEditingController _docNumberController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isUploading = false;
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
      _kycStatusData = await _repository.fetchKycStatus();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _pickDocumentImage(ImageSource source) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
    );
    if (file == null) return;

    setState(() {
      _docImageFile = file;
      _uploadedDocUrl = null;
      _uploadError = null;
      _isUploading = true;
    });

    try {
      final workerId = _repository.profileNotifier.value.id.isNotEmpty
          ? _repository.profileNotifier.value.id
          : 'unknown';
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('kyc-documents')
          .child(workerId)
          .child('${_selectedDocType}_${DateTime.now().millisecondsSinceEpoch}.jpg');

      await storageRef.putFile(File(file.path));
      final url = await storageRef.getDownloadURL();

      if (mounted) {
        setState(() {
          _uploadedDocUrl = url;
          _isUploading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _docImageFile = null;
          _uploadedDocUrl = null;
          _isUploading = false;
          _uploadError = 'Upload failed. Please retry.';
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
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(context);
                _pickDocumentImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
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
        const SnackBar(
          content: Text('Please attach a photo of your document before submitting.'),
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
          const SnackBar(
            content: Text('KYC document submitted for verification successfully.'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadKycStatus();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to submit KYC document. Please check the document details.'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Network error submitting document.'),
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
        title: const Text('Partner Identity & KYC'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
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
                            ? 'KYC document expired — please resubmit to continue receiving jobs. / दस्तावेज़ समाप्त हो गया है।'
                            : 'KYC document expiring within 30 days (${expiresAt.toIso8601String().split("T").first}). Please renew soon.',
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
                                    'Verification Status',
                                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                  ),
                                  Text(
                                    status,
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
                            'Active ID: $maskedNumber',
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
                                    'Rejection Reason: $rejectionReason',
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
                    const FixKaroSectionCard(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 48, color: FixKaroDesignSystem.successGreen),
                          SizedBox(height: 12),
                          Text(
                            'KYC Document Verified',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Your identity documents have been verified by the FixKaro Partner Operations team. You are qualified for automated dispatch and job assignment.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                          ),
                        ],
                      ),
                    )
                  else if (isPending)
                    const FixKaroSectionCard(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.access_time_rounded, size: 48, color: FixKaroDesignSystem.warningAmber),
                          SizedBox(height: 12),
                          Text(
                            'Verification Under Review',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Your document is currently in the verification queue. Admin operations will review it shortly. You will be notified upon verification.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Text(
                      isRejected ? 'Resubmit Verification Document' : 'Submit Identity Document',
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
                              decoration: const InputDecoration(labelText: 'Document Type'),
                              items: const [
                                DropdownMenuItem(value: 'AADHAAR', child: Text('Aadhaar Card')),
                                DropdownMenuItem(value: 'PAN_CARD', child: Text('PAN Card')),
                                DropdownMenuItem(value: 'DRIVING_LICENSE', child: Text('Driving License')),
                                DropdownMenuItem(value: 'VOTER_ID', child: Text('Voter ID')),
                              ],
                              onChanged: (val) => setState(() => _selectedDocType = val ?? 'AADHAAR'),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _docNumberController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: InputDecoration(
                                labelText: 'Document Number',
                                hintText: _selectedDocType == 'AADHAAR'
                                    ? '12-digit Aadhaar Number'
                                    : _selectedDocType == 'PAN_CARD'
                                        ? '10-character PAN (e.g. ABCDE1234F)'
                                        : 'Valid document registration number',
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) return 'Document number is required';
                                if (_selectedDocType == 'AADHAAR' && val.replaceAll(RegExp(r'\D'), '').length != 12) {
                                  return 'Aadhaar must be 12 digits';
                                }
                                if (_selectedDocType == 'PAN_CARD' && val.trim().length != 10) {
                                  return 'PAN card must be 10 characters';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 18),

                            // Document photo upload
                            const Text(
                              'Document Photo',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Capture or upload a clear photo of your document (front side).',
                              style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                            ),
                            const SizedBox(height: 10),

                            if (_docImageFile != null) ...[
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.file(
                                      File(_docImageFile!.path),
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
                                      child: const Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                          SizedBox(height: 8),
                                          Text('Uploading...', style: TextStyle(color: Colors.white, fontSize: 12)),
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

                            OutlinedButton.icon(
                              icon: Icon(
                                _uploadedDocUrl != null ? Icons.check_circle_outline : Icons.add_a_photo_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _isUploading
                                    ? 'Uploading...'
                                    : _uploadedDocUrl != null
                                        ? 'Change Document Photo'
                                        : 'Add Document Photo',
                              ),
                              onPressed: _isUploading ? null : _showSourcePicker,
                            ),

                            const SizedBox(height: 18),
                            ElevatedButton(
                              onPressed: (_isSubmitting || _isUploading) ? null : _handleSubmit,
                              child: _isSubmitting
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                  : Text(isRejected ? 'Resubmit Document' : 'Submit for Verification'),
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
