import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/review_photo_upload_service.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';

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

  String get _ratingLabel {
    switch (_selectedRating) {
      case 5:
        return '⭐ 5.0 — Excellent, exceeded expectations!';
      case 4:
        return '⭐ 4.0 — Good, satisfied with the repair';
      case 3:
        return '⭐ 3.0 — Average, could be improved';
      case 2:
        return '⭐ 2.0 — Below expectations';
      case 1:
        return '⭐ 1.0 — Unsatisfactory experience';
      default:
        return 'Tap a star to rate your specialist';
    }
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
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final workerName = widget.booking.assignedProfessional?.name ?? 'FixKaro Specialist';

    return CustomerWebResponsiveContainer(
      padding: EdgeInsets.symmetric(
        vertical: isMobile ? 16 : 32,
        horizontal: isMobile ? 12 : 20,
      ),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Dimensional3DCard(
              elevation: 3,
              backgroundColor: Colors.white,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
              padding: EdgeInsets.all(isMobile ? 16 : 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // ── Top Header ──────────────────────────────────────
                  Row(
                    children: [
                      if (widget.onBack != null) ...[
                        InkWell(
                          onTap: _isSubmitting ? null : widget.onBack,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          'Rate Your Service',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isMobile ? 18 : 20,
                            fontWeight: FontWeight.w900,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                          border: Border.all(
                            color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, size: 13, color: FixKaroDesignSystem.brandOrange),
                            const SizedBox(width: 3),
                            Text(
                              '$_selectedRating.0',
                              style: const TextStyle(
                                color: FixKaroDesignSystem.brandOrange,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // ── Service & Specialist Card ───────────────────────
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.ivoryMist,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.build_circle_outlined, size: 15, color: FixKaroDesignSystem.brandOrange),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                widget.booking.service.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: FixKaroDesignSystem.brandNavy,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.verified_user_rounded, size: 14, color: FixKaroDesignSystem.successGreen),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Specialist: $workerName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // ── 3D Star Rating Bar ──────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      final isFilled = star <= _selectedRating;
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: isMobile ? 3 : 6),
                        child: InkWell(
                          onTap: _isSubmitting ? null : () => setState(() => _selectedRating = star),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isFilled
                                  ? FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12)
                                  : FixKaroDesignSystem.heroSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isFilled
                                    ? FixKaroDesignSystem.brandOrange
                                    : FixKaroDesignSystem.cardBorder,
                                width: isFilled ? 1.5 : 1.0,
                              ),
                              boxShadow: isFilled
                                  ? [
                                      BoxShadow(
                                        color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.25),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Icon(
                              isFilled ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: isFilled
                                  ? FixKaroDesignSystem.brandOrange
                                  : FixKaroDesignSystem.mutedBrown.withValues(alpha: 0.6),
                              size: isMobile ? 26 : 32,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _ratingLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                  const SizedBox(height: 22),

                  // ── Feedback Chips ("What went well?") ──────────────
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'What went well?',
                      style: TextStyle(
                        color: FixKaroDesignSystem.brandNavy,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _tags.map((tag) {
                        final isSelected = _selectedTags.contains(tag);
                        return InkWell(
                          onTap: _isSubmitting
                              ? null
                              : () {
                                  setState(() {
                                    if (isSelected) {
                                      _selectedTags.remove(tag);
                                    } else {
                                      _selectedTags.add(tag);
                                    }
                                  });
                                },
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? FixKaroDesignSystem.brandNavy
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                              border: Border.all(
                                color: isSelected
                                    ? FixKaroDesignSystem.brandNavy
                                    : FixKaroDesignSystem.cardBorder,
                                width: 1.2,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.2),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isSelected) ...[
                                  const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  tag,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : FixKaroDesignSystem.brandNavy,
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Feedback TextField ──────────────────────────────
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Your Feedback (Optional)',
                      style: TextStyle(
                        color: FixKaroDesignSystem.brandNavy,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _commentController,
                    maxLines: 3,
                    enabled: !_isSubmitting,
                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Share your repair experience...',
                      hintStyle: TextStyle(
                        color: FixKaroTheme.mutedText.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: FixKaroDesignSystem.heroSurface,
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Photo Attachments ───────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Attach Photos (Optional)',
                          style: TextStyle(
                            color: FixKaroDesignSystem.brandNavy,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (_photos.length < _maxPhotos)
                        TextButton.icon(
                          onPressed: _isSubmitting ? null : _pickPhoto,
                          icon: const Icon(Icons.add_photo_alternate_outlined, size: 15, color: FixKaroDesignSystem.brandOrange),
                          label: const Text(
                            'Add Photo',
                            style: TextStyle(
                              color: FixKaroDesignSystem.brandOrange,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_photos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(_photos.length, (index) {
                          final photo = _photos[index];
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                              boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.image_outlined, size: 14, color: FixKaroDesignSystem.brandNavy),
                                const SizedBox(width: 6),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 120),
                                  child: Text(
                                    photo.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.brandNavy),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: _isSubmitting ? null : () => _removePhoto(index),
                                  child: const Icon(Icons.close_rounded, size: 14, color: FixKaroDesignSystem.mutedBrown),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],

                  // ── Error Banner ────────────────────────────────────
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _errorMessage = null),
                            child: const Icon(Icons.close_rounded, color: FixKaroDesignSystem.errorRose, size: 16),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // ── Submit Button ───────────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _handleSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                        elevation: 2,
                        shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text(
                              'Submit Rating & Review',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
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
