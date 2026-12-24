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
import '../../../../core/services/localization_service.dart';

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

  /// The tags are sent to the server in English; this is the name shown on the chip.
  static String _tagLabel(String tag) => switch (tag) {
        'On Time' => tr('web.rating.tag_on_time'),
        'Clean Work' => tr('web.rating.tag_clean_work'),
        'Polite Specialist' => tr('web.rating.tag_polite'),
        'Fast Repair' => tr('web.rating.tag_fast'),
        'Great Value' => tr('web.rating.tag_value'),
        'Transparent Pricing' => tr('web.rating.tag_pricing'),
        _ => tag,
      };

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
        return tr('web.rating.5_0_excellent_exceeded_expectations');
      case 4:
        return tr('web.rating.4_0_good_satisfied_with');
      case 3:
        return tr('web.rating.3_0_average_could_be');
      case 2:
        return tr('web.rating.2_0_below_expectations');
      case 1:
        return tr('web.rating.1_0_unsatisfactory_experience');
      default:
        return tr('web.rating.tap_a_star_to_rate');
    }
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= _maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('web.rating.maximum_3_photos_allowed'))),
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
          SnackBar(content: Text(tr('web.rating.could_not_attach_photo_please'))),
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
        SnackBar(content: Text(tr('web.rating.please_select_a_star_rating'))),
      );
      return;
    }

    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    List<String> uploadedUrls = [];
    String? photoProblem;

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
          // The review still goes; the customer is told the photos did not
          if (e is ReviewPhotoUploadException) photoProblem = e.message;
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
          SnackBar(content: Text(photoProblem ?? tr('web.rating.thank_you_your_rating_and'))),
        );
        widget.onSubmitted?.call();
      } else {
        setState(() {
          _errorMessage = tr('web.rating.could_not_record_review_for');
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = tr('web.rating.an_error_occurred_while_submitting');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final workerName = widget.booking.assignedProfessional?.name ?? tr('fixkaro_specialist');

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
                          tr('web.rating.rate_your_service'),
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
                              tr('web.rating.0', {'selectedRating': _selectedRating}),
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
                                tr('web.rating.specialist', {'workerName': workerName}),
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr('web.rating.what_went_well'),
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
                                  _tagLabel(tag),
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr('web.rating.your_feedback_optional'),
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
                      hintText: tr('web.rating.share_your_repair_experience'),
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
                      Expanded(
                        child: Text(
                          tr('web.rating.attach_photos_optional'),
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
                          label: Text(
                            tr('web.rating.add_photo'),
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
                          : Text(
                              tr('web.rating.submit_rating_review'),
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
