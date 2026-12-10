import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../services/worker_photo_service.dart';
import '../../../l10n/app_localizations.dart';
import 'worker_job_receipt_screen.dart';

class WorkerBeforeAfterProofScreen extends StatefulWidget {
  const WorkerBeforeAfterProofScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
    this.serviceTitle = 'Field Service',
  });

  final String jobId;
  final String taskNumber;
  final String serviceTitle;

  @override
  State<WorkerBeforeAfterProofScreen> createState() => _WorkerBeforeAfterProofScreenState();
}

class _WorkerBeforeAfterProofScreenState extends State<WorkerBeforeAfterProofScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  bool _isSubmitting = false;

  final List<String> _beforePhotos = [];
  final List<String> _afterPhotos = [];
  final Map<String, bool> _checklist = {
    'Pre-service baseline operating inspection': true,
    'Appliance serial number & safety earthing verified': true,
    'Cleaned and replacement components tested': false,
    'Post-service customer demonstration & seal': false,
  };
  final TextEditingController _summaryController = TextEditingController(
    text: 'Completed service adhering to FixKaro standard SOP. Tested operational parameters.',
  );

  Map<String, dynamic>? _existingProof;

  @override
  void initState() {
    super.initState();
    _loadProof();
  }

  @override
  void dispose() {
    _summaryController.dispose();
    super.dispose();
  }

  Future<void> _loadProof() async {
    setState(() => _isLoading = true);
    try {
      final p = await _repository.fetchBeforeAfterProof(widget.jobId);
      if (mounted) {
        setState(() {
          _existingProof = p;
          if (p != null) {
            _beforePhotos.clear();
            _beforePhotos.addAll((p['beforePhotos'] as List<dynamic>?)?.cast<String>() ?? []);
            _afterPhotos.clear();
            _afterPhotos.addAll((p['afterPhotos'] as List<dynamic>?)?.cast<String>() ?? []);
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<File> compressPhotoForUpload(File file) =>
      WorkerPhotoService.compressForUpload(file);

  void _addMockPhoto(bool isBefore) {
    setState(() {
      final id = DateTime.now().millisecondsSinceEpoch.toString().substring(8);
      if (isBefore) {
        _beforePhotos.add('https://fixkaro.in/storage/proof/before_$id.jpg');
      } else {
        _afterPhotos.add('https://fixkaro.in/storage/proof/after_$id.jpg');
      }
    });
  }

  Future<void> _submitProof() async {
    if (_beforePhotos.isEmpty || _afterPhotos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('At least 1 Before photo and 1 After photo are mandatory.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final checklistItems = _checklist.entries.map((e) => {'title': e.key, 'done': e.value}).toList();
      final res = await _repository.submitBeforeAfterProof(
        widget.jobId,
        beforePhotos: _beforePhotos,
        afterPhotos: _afterPhotos,
        checklistCompleted: checklistItems,
        workSummary: _summaryController.text.trim(),
      );

      if (mounted) {
        setState(() {
          _existingProof = res;
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Proof submitted! Linked to Service Passport & Job Receipt.'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final passportRef = _existingProof?['passportReferenceId'] ?? 'PSP-${widget.jobId.toUpperCase().replaceAll(RegExp(r'\D'), '')}';

    return Scaffold(
      appBar: AppBar(
        title: Text('Before & After Proof (#${widget.taskNumber})'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Passport Link Hero Badge
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.verified_rounded, color: FixKaroTheme.softFawn, size: 20),
                            const SizedBox(width: 8),
                            const Text('Service Passport & Receipt Evidence', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text('MANDATORY', style: TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Passport Reference: $passportRef', style: const TextStyle(color: FixKaroTheme.softFawn, fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white30),
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => WorkerJobReceiptScreen(bookingId: widget.jobId)),
                                );
                              },
                              icon: const Icon(Icons.receipt_long_rounded, size: 16),
                              label: const Text('View Job Receipt', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 1. Before Photos Section
                  _buildPhotoSection(
                    title: '1. Before Service Photos (Initial State)',
                    subtitle: 'Capture appliance/site condition before opening or starting repair.',
                    photos: _beforePhotos,
                    isBefore: true,
                  ),
                  const SizedBox(height: 16),

                  // 2. Checklist Section
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('2. Mandatory Execution Checklist', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 8),
                        ..._checklist.keys.map((key) {
                          return CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(key, style: const TextStyle(fontSize: 13)),
                            value: _checklist[key],
                            activeColor: FixKaroDesignSystem.successGreen,
                            onChanged: (val) {
                              setState(() => _checklist[key] = val ?? false);
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. After Photos Section
                  _buildPhotoSection(
                    title: '3. After Service Photos (Completed State)',
                    subtitle: 'Capture cleaned area, replaced part, and operational testing readout.',
                    photos: _afterPhotos,
                    isBefore: false,
                  ),
                  const SizedBox(height: 16),

                  // 4. Work Summary
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('4. Technician Work Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _summaryController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            hintText: 'Describe actions taken during the service call...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Submit Button
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroTheme.softFawn,
                      foregroundColor: FixKaroTheme.carbonBlack,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isSubmitting ? null : _submitProof,
                    icon: _isSubmitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.verified_rounded),
                    label: Text(
                      _isSubmitting ? 'Submitting Proof...' : 'Submit Before/After Proof',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  Widget _buildPhotoSection({
    required String title,
    required String subtitle,
    required List<String> photos,
    required bool isBefore,
  }) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
          const SizedBox(height: 12),
          if (photos.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.softSand,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.cardBorder, style: BorderStyle.solid),
              ),
              child: Column(
                children: [
                  const Icon(Icons.camera_alt_outlined, size: 36, color: FixKaroTheme.mutedText),
                  const SizedBox(height: 8),
                  Text('No ${isBefore ? "before" : "after"} photos uploaded yet', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _addMockPhoto(isBefore),
                    icon: const Icon(Icons.add_a_photo_rounded, size: 16),
                    label: Text(AppLocalizations.of(context)?.capturePhoto ?? 'Capture Photo'),
                  ),
                ],
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...photos.map((url) {
                  return Stack(
                    children: [
                      Container(
                        width: 90,
                        height: 90,
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.cardBorder,
                          borderRadius: BorderRadius.circular(8),
                          image: const DecorationImage(
                            image: NetworkImage('https://images.unsplash.com/photo-1581092160607-ee22621dd758?w=200'),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => photos.remove(url));
                          },
                          child: Container(
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            padding: const EdgeInsets.all(3),
                            child: const Icon(Icons.close, size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  );
                }),
                InkWell(
                  onTap: () => _addMockPhoto(isBefore),
                  child: Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.softSand,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, size: 24, color: FixKaroTheme.mutedText),
                        SizedBox(height: 4),
                        Text('Add', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
