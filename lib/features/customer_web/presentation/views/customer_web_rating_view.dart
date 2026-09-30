import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/review_photo_upload_service.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../widgets/customer_web_responsive_container.dart';

class CustomerWebRatingView extends StatefulWidget {
  final BookingModel booking;
  final VoidCallback? onSubmitted;
  final VoidCallback? onBack;

  const CustomerWebRatingView({
    super.key,
    required this.booking,
    this.onSubmitted,
    this.onBack,
  });

  @override
  State<CustomerWebRatingView> createState() => _CustomerWebRatingViewState();
}

class _CustomerWebRatingViewState extends State<CustomerWebRatingView> {
  int _selectedRating = 5;
  final _commentController = TextEditingController();
  final Set<String> _selectedTags = {'On Time', 'Clean Work'};
  final List<XFile> _photos = [];
  final ImagePicker _picker = ImagePicker();
  bool _isSubmitting = false;
  String? _errorMessage;
  static const int _maxPhotos = 3;

  final List<String> _tags = [
    'On Time',
    'Clean Work',
    'Polite Specialist',
    'Fast Repair',
    'Great Value',
    'Transparent Pricing',
  ];

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= _maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 3 photos allowed.')),
      );
      return;
    }
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (file != null && mounted) {
        setState(() => _photos.add(file));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not attach photo. Please try again.')),
        );
      }
    }
  }

  void _removePhoto(int index) {
    if (index >= 0 && index < _photos.length) {
      setState(() => _photos.removeAt(index));
    }
  }

  void _handleSubmit() async {
    if (_selectedRating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a star rating.')),
      );
      return;
    }

    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    List<String> uploadedUrls = [];

    try {
      if (_photos.isNotEmpty) {
        final customerId =
            AuthRepository.instance.currentUserNotifier.value?.id ??
            widget.booking.id;
        try {
          uploadedUrls = await ReviewPhotoUploadService.instance.uploadPhotos(
            bookingId: widget.booking.id,
            customerId: customerId,
            photos: _photos,
          );
        } catch (e) {
          debugPrint('Photo upload fallback: $e');
        }
      }

      final review = BookingReview(
        rating: _selectedRating.toDouble(),
        feedbackTags: _selectedTags.toList(),
        comment: _commentController.text.trim().isEmpty ? null : _commentController.text.trim(),
        photoUrls: uploadedUrls,
        createdAt: DateTime.now(),
      );

      final success = await BookingRepository.instance.submitBookingReview(
        widget.booking.id,
        review,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you! Your rating and review have been submitted.')),
        );
        widget.onSubmitted?.call();
      } else {
        setState(() {
          _errorMessage = 'Could not record review for this booking. Please try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'An error occurred while submitting your review. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final workerName = widget.booking.assignedProfessional?.name ?? 'FixKaro Pro';

    return CustomerWebResponsiveContainer(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: FixKaroTheme.carbonBlack.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.onBack != null)
                        IconButton(
                          onPressed: widget.onBack,
                          icon: const Icon(Icons.arrow_back, color: FixKaroTheme.mutedText),
                        )
                      else
                        const SizedBox(width: 32),
                      const Flexible(
                        child: Text(
                          'Rate Your Service',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 32),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.booking.service.name,
                    style: const TextStyle(color: FixKaroTheme.softFawn, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  Text(
                    'Specialist: $workerName',
                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                  ),
                  const SizedBox(height: 24),

                  // Star row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return IconButton(
                        onPressed: () => setState(() => _selectedRating = star),
                        icon: Icon(
                          star <= _selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: FixKaroDesignSystem.warningAmber,
                          size: 36,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),

                  // Tags
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'What went well?',
                      style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _tags.map((tag) {
                      final isSelected = _selectedTags.contains(tag);
                      return FilterChip(
                        label: Text(tag),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedTags.add(tag);
                            } else {
                              _selectedTags.remove(tag);
                            }
                          });
                        },
                        selectedColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                        backgroundColor: FixKaroDesignSystem.ivoryMist,
                        labelStyle: TextStyle(
                          color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: isSelected ? FixKaroTheme.softFawn : FixKaroDesignSystem.cardBorder,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Feedback TextField
                  TextField(
                    controller: _commentController,
                    maxLines: 3,
                    style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Share your repair experience (optional)...',
                      hintStyle: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.6), fontSize: 13),
                      filled: true,
                      fillColor: FixKaroDesignSystem.ivoryMist,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: FixKaroTheme.softFawn, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Photo attachments
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Attach Photos (Optional)',
                          style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        if (_photos.length < _maxPhotos)
                          TextButton.icon(
                            onPressed: _isSubmitting ? null : _pickPhoto,
                            icon: const Icon(Icons.add_photo_alternate_outlined, size: 16, color: FixKaroTheme.softFawn),
                            label: const Text(
                              'Add Photo',
                              style: TextStyle(color: FixKaroTheme.softFawn, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_photos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: List.generate(_photos.length, (index) {
                        final photo = _photos[index];
                        return Chip(
                          avatar: const Icon(Icons.image, size: 16, color: FixKaroTheme.softFawn),
                          label: Text(
                            photo.name.length > 18 ? '${photo.name.substring(0, 15)}...' : photo.name,
                            style: const TextStyle(fontSize: 11, color: FixKaroTheme.carbonBlack),
                          ),
                          deleteIcon: const Icon(Icons.close, size: 14),
                          onDeleted: _isSubmitting ? null : () => _removePhoto(index),
                          backgroundColor: FixKaroDesignSystem.ivoryMist,
                          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                        );
                      }),
                    ),
                  ],

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _errorMessage = null),
                            child: const Icon(Icons.close, color: FixKaroDesignSystem.errorRose, size: 16),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroTheme.softFawn,
                        foregroundColor: FixKaroTheme.carbonBlack,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Submit Rating & Review', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
