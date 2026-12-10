import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';

class WarrantyClaimSheet extends StatefulWidget {
  const WarrantyClaimSheet({
    super.key,
    required this.booking,
  });

  final BookingModel booking;

  static Future<void> show(BuildContext context, BookingModel booking) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => WarrantyClaimSheet(booking: booking),
    );
  }

  @override
  State<WarrantyClaimSheet> createState() => _WarrantyClaimSheetState();
}

class _WarrantyClaimSheetState extends State<WarrantyClaimSheet> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isEligible = false;
  String? _ineligibleReason;
  int _daysRemaining = 30;

  String _selectedCategory = 'WORK_QUALITY_DEFECT';
  final _descriptionController = TextEditingController();
  String? _submittedClaimId;

  final Map<String, String> _categories = {
    'WORK_QUALITY_DEFECT': 'Work Quality Issue / Incomplete Fix',
    'RECURRING_PROBLEM': 'Same Issue Reoccurred',
    'DAMAGED_PART': 'Fitted Component / Part Defect',
    'WORKER_FOLLOWUP': 'Follow-Up Inspection Required',
    'OTHER': 'Other Quality Concern',
  };

  @override
  void initState() {
    super.initState();
    _checkEligibility();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _checkEligibility() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiClient().get(
        '/api/v1/bookings/${widget.booking.id}/warranty-eligibility',
      );

      if (!mounted) return;

      if (res is Map<String, dynamic> && res['success'] == true) {
        final data = res['data'] as Map<String, dynamic>? ?? {};
        setState(() {
          _isEligible = data['isEligible'] as bool? ?? true;
          _daysRemaining = data['daysRemaining'] as int? ?? 30;
          _isLoading = false;
        });
      } else {
        final data = res is Map<String, dynamic> ? res['data'] : null;
        final reason = (data is Map ? data['reason'] : null) ??
            (res is Map ? (res['error'] is Map ? res['error']['message'] : null) : null) ??
            'This booking is no longer eligible for a 30-day warranty claim.';
        setState(() {
          _isEligible = false;
          _ineligibleReason = reason.toString();
          _isLoading = false;
        });
      }
    } catch (_) {
      // Fallback: check locally if booking completed within 30 days
      if (!mounted) return;
      final diff = DateTime.now().difference(widget.booking.date).inDays;
      if (diff <= 30) {
        setState(() {
          _isEligible = true;
          _daysRemaining = 30 - diff;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isEligible = false;
          _ineligibleReason = '30-day warranty window has expired for this booking.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _submitClaim() async {
    final desc = _descriptionController.text.trim();
    if (desc.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe the issue in at least 10 characters.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await ApiClient().post(
        '/api/v1/customer/warranty-claims',
        body: {
          'bookingId': widget.booking.id,
          'issueCategory': _selectedCategory,
          'description': desc,
        },
      );

      if (!mounted) return;

      if (res is Map<String, dynamic> && res['success'] == true) {
        final data = res['data'] as Map<String, dynamic>? ?? {};
        final claimId = data['id']?.toString() ?? 'CLAIM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
        setState(() {
          _isSubmitting = false;
          _submittedClaimId = claimId;
        });
      } else {
        final err = res is Map ? (res['error'] is Map ? res['error']['message'] : res['message']) : 'Failed to submit warranty claim.';
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: FixKaroDesignSystem.errorRose,
            content: Text(err?.toString() ?? 'Failed to submit claim.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: FixKaroDesignSystem.errorRose,
          content: Text('Submission error: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: FixKaroDesignSystem.spacingLg,
          right: FixKaroDesignSystem.spacingLg,
          top: FixKaroDesignSystem.spacingLg,
          bottom: MediaQuery.of(context).viewInsets.bottom + FixKaroDesignSystem.spacingLg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      color: FixKaroDesignSystem.successGreen,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '30-Day FixKaro Guarantee',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Claim Free Re-Inspection & Rework',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              if (_isLoading) ...[
                const SizedBox(height: 32),
                const Center(
                  child: FixKaroLoadingState(message: 'Checking warranty eligibility...'),
                ),
                const SizedBox(height: 32),
              ] else if (_submittedClaimId != null) ...[
                // Success Confirmation
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    border: Border.all(color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 48),
                      const SizedBox(height: 10),
                      Text(
                        'Warranty Claim Registered!',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: FixKaroDesignSystem.successGreen,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Claim Reference: $_submittedClaimId',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Our customer protection team has received your warranty claim. A certified technician will be assigned for a zero-cost rework visit.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ] else if (!_isEligible) ...[
                // Ineligible State
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    border: Border.all(color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: FixKaroDesignSystem.warningAmber, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _ineligibleReason ?? 'This booking is not eligible for warranty claim.',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ] else ...[
                // Form
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.softSand,
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.booking.service.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Warranty Active: $_daysRemaining day(s) remaining for zero-cost rework.',
                        style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                Text('Issue Category', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.category_outlined, color: FixKaroTheme.softFawn),
                  ),
                  items: _categories.entries.map((e) {
                    return DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value, style: const TextStyle(fontSize: 13.5)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
                const SizedBox(height: 14),

                FixKaroInputField(
                  label: 'Describe the Problem',
                  hintText: 'Explain the recurrence or quality defect in detail...',
                  controller: _descriptionController,
                  keyboardType: TextInputType.multiline,
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitClaim,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Submit Warranty Claim'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
