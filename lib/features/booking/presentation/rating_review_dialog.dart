import 'dart:io';

import '../../../core/network/user_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/auth_repository.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/booking_repository.dart';
import '../data/review_photo_upload_service.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';

class RatingReviewDialog extends StatefulWidget {
  const RatingReviewDialog({
    super.key,
    required this.booking,
  });

  final BookingModel booking;

  /// Returns true if the review was submitted successfully, false/null otherwise.
  static Future<bool?> show(BuildContext context, BookingModel booking) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RatingReviewDialog(booking: booking),
    );
  }

  @override
  State<RatingReviewDialog> createState() => _RatingReviewDialogState();
}

class _RatingReviewDialogState extends State<RatingReviewDialog> {
  double _rating = 0;
  final Set<String> _selectedTags = {};
  final TextEditingController _commentController = TextEditingController();

  /// Picked photos (XFile from image_picker — works on mobile + web).
  final List<XFile> _photos = [];
  bool _isSubmitting = false;
  bool _alreadySubmitted = false;
  // Per-photo upload progress [0.0 – 1.0]
  final List<double> _uploadProgress = [];
  String? _uploadError;

  static const int _maxPhotos = 3;
  /// The tags are sent to the server in English; this is the name shown on the chip.
  static String _tagLabel(String tag) => switch (tag) {
        'Punctual & On Time' => tr('rating_review.tag_punctual'),
        'Professional Behavior' => tr('rating_review.tag_behavior'),
        'Clean & Neat Work' => tr('rating_review.tag_clean'),
        'Expert Diagnosis' => tr('rating_review.tag_diagnosis'),
        'Transparent Pricing' => tr('rating_review.tag_pricing'),
        'Polite & Courteous' => tr('rating_review.tag_polite'),
        _ => tag,
      };

  static const List<String> _feedbackOptions = [
    'Punctual & On Time',
    'Professional Behavior',
    'Clean & Neat Work',
    'Expert Diagnosis',
    'Transparent Pricing',
    'Polite & Courteous',
  ];

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    // Guard: if review already submitted prevent re-entry
    _alreadySubmitted = widget.booking.review != null;
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_photos.length >= _maxPhotos) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(tr('rating_review.maximum_photos_allowed', {'_maxPhotos': _maxPhotos})),
          ),
        );
      return;
    }
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (file != null && mounted) {
        setState(() => _photos.add(file));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(tr('rating_review.could_not_pick_photo_please'))),
          );
      }
    }
  }

  void _showPhotoSourceSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('rating_review.choose_from_gallery')),
              onTap: () {
                Navigator.of(context).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
            // Camera not available on web
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: Text(tr('rating_review.take_a_photo')),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickPhoto(ImageSource.camera);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitReview() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(tr('rating_review.please_select_a_star_rating'))),
        );
      return;
    }

    if (_isSubmitting || _alreadySubmitted) return;
    setState(() {
      _isSubmitting = true;
      _uploadError = null;
      _uploadProgress
        ..clear()
        ..addAll(List.filled(_photos.length, 0.0));
    });

    List<String> uploadedUrls = [];

    try {
      // ── 1. Upload photos to Firebase Storage ─────────────────────
      if (_photos.isNotEmpty) {
        final customerId =
            AuthRepository.instance.currentUserNotifier.value?.id ??
            widget.booking.id;
        uploadedUrls = await ReviewPhotoUploadService.instance.uploadPhotos(
          bookingId: widget.booking.id,
          customerId: customerId,
          photos: _photos,
          onProgress: (index, progress) {
            if (mounted && index < _uploadProgress.length) {
              setState(() => _uploadProgress[index] = progress);
            }
          },
        );
      }

      // ── 2. Submit review with real CDN URLs ───────────────────────
      final review = BookingReview(
        rating: _rating,
        feedbackTags: _selectedTags.toList(),
        comment: _commentController.text.trim().isEmpty
            ? null
            : _commentController.text.trim(),
        photoUrls: uploadedUrls,
        createdAt: DateTime.now(),
      );

      final success = await BookingRepository.instance.submitBookingReview(
        widget.booking.id,
        review,
      );

      if (success) {
        AnalyticsService.instance.logReviewSubmitted(widget.booking.id);
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _alreadySubmitted = success;
      });
      Navigator.of(context).pop(success);
    } on ReviewPhotoUploadException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _uploadError = e.message; // already in the customer's language
      });
    } catch (e) {
      if (!mounted) return;
      final errStr = e.toString();
      final errorMsg = (errStr.contains('DUPLICATE_REVIEW') || errStr.contains('already been submitted'))
          ? tr('rating_review.already_reviewed')
          : (errStr.contains('SocketException') || errStr.contains('Network') || errStr.contains('Connection refused') || errStr.contains('Failed to fetch'))
              ? tr('rating_review.network_error')
              : userMessage(e, fallbackKey: 'rating_review.unable_to_submit_review_right');
      setState(() {
        _isSubmitting = false;
        _uploadError = errorMsg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show already-reviewed state
    if (_alreadySubmitted && widget.booking.review != null) {
      return _AlreadyReviewedDialog(review: widget.booking.review!);
    }

    return AlertDialog(
      title: Text(
        tr('rating_review.rate_service', {'service': widget.booking.service.name}),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Star Rating ──────────────────────────────────────────
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(5, (i) {
                    final starVal = i + 1.0;
                    return IconButton(
                      icon: Icon(
                        starVal <= _rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: Colors.amber,
                        size: 34,
                      ),
                      onPressed:
                          _isSubmitting ? null : () => setState(() => _rating = starVal),
                    );
                  }),
                ),
              ),
              Center(
                child: Text(
                  _ratingLabel(_rating),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: FixKaroTheme.mutedText,
                      ),
                ),
              ),
              const SizedBox(height: 14),

              // ── Feedback Tags ─────────────────────────────────────────
              Text(
                tr('rating_review.what_went_well'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _feedbackOptions.map((tag) {
                  final isSelected = _selectedTags.contains(tag);
                  return FilterChip(
                    label: Text(_tagLabel(tag)),
                    selected: isSelected,
                    selectedColor: FixKaroTheme.softFawn,
                    onSelected: _isSubmitting
                        ? null
                        : (val) => setState(() {
                              if (val) {
                                _selectedTags.add(tag);
                              } else {
                                _selectedTags.remove(tag);
                              }
                            }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // ── Written Review ────────────────────────────────────────
              TextField(
                controller: _commentController,
                maxLines: 3,
                maxLength: 500,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: tr('rating_review.write_a_review_optional'),
                  hintText: tr('rating_review.tell_us_more_about_your'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),

              // ── Photo Attachments ─────────────────────────────────────
              Row(
                children: [
                  Text(
                    tr('rating_review.add_photos', {'_photos': _photos.length, '_maxPhotos': _maxPhotos}),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Spacer(),
                  if (_photos.length < _maxPhotos)
                    TextButton.icon(
                      onPressed: _isSubmitting ? null : _showPhotoSourceSheet,
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                      label: Text(tr('rating_review.add')),
                    ),
                ],
              ),
              if (_photos.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 88,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _photos.length,
                    separatorBuilder: (context2, i) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final photo = _photos[index];
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: kIsWeb
                                ? FutureBuilder<Uint8List>(
                                    future: photo.readAsBytes(),
                                    builder: (ctx, snap) {
                                      if (snap.hasData) {
                                        return Image.memory(
                                          snap.data!,
                                          width: 80,
                                          height: 80,
                                          fit: BoxFit.cover,
                                        );
                                      }
                                      return const SizedBox(
                                        width: 80,
                                        height: 80,
                                        child: Center(
                                            child: CircularProgressIndicator()),
                                      );
                                    },
                                  )
                                : Image.file(
                                    File(photo.path),
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    errorBuilder: (errCtx, err, st) => Container(
                                      width: 80,
                                      height: 80,
                                      color: FixKaroDesignSystem.cardSurface,
                                      child: const Icon(Icons.broken_image_outlined),
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: -6,
                            right: -6,
                            child: GestureDetector(
                              onTap: _isSubmitting
                                  ? null
                                  : () => setState(() => _photos.removeAt(index)),
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(
                                  color: FixKaroDesignSystem.errorRose,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        // Upload progress bars (shown per-photo during upload)
        if (_isSubmitting && _uploadProgress.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('rating_review.uploading_photos'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                ...List.generate(_uploadProgress.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: LinearProgressIndicator(
                      value: _uploadProgress[i],
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }),
              ],
            ),
          ),
        // Upload / submit error
        if (_uploadError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _uploadError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FixKaroDesignSystem.errorRose,
                        ),
                  ),
                ),
              ],
            ),
          ),
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
          child: Text(tr('rating_review.cancel')),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submitReview,
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_uploadError != null ? tr('rating_review.retry') : tr('rating_review.submit_review')),
        ),
      ],
    );
  }

  String _ratingLabel(double r) {
    if (r == 0) return tr('rating_review.tap_star');
    if (r <= 1) return tr('rating_review.poor');
    if (r <= 2) return tr('rating_review.fair');
    if (r <= 3) return tr('rating_review.good');
    if (r <= 4) return tr('rating_review.very_good');
    return tr('rating_review.excellent');
  }
}

/// Shown when the booking already has a submitted review.
class _AlreadyReviewedDialog extends StatelessWidget {
  const _AlreadyReviewedDialog({required this.review});
  final BookingReview review;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('rating_review.your_review')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(5, (i) {
              return Icon(
                i + 1 <= review.rating
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: Colors.amber,
                size: 24,
              );
            }),
          ),
          if (review.feedbackTags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: review.feedbackTags
                  .map((t) => Chip(label: Text(t)))
                  .toList(),
            ),
          ],
          if (review.comment != null) ...[
            const SizedBox(height: 10),
            Text(review.comment!),
          ],
          if (review.photoUrls.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              tr('rating_review.photo_s_attached', {'photoUrls': review.photoUrls.length}),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('rating_review.close')),
        ),
      ],
    );
  }
}
