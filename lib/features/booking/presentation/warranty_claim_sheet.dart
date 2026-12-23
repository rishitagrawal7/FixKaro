import 'package:flutter/material.dart';
import '../../../core/network/user_message.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';

class WarrantyClaimSheet extends StatefulWidget {
  const WarrantyClaimSheet({
    super.key,
    required this.booking,
    this.checkEligibility,
  });

  final BookingModel booking;

  /// Asks the server whether the job is still covered; tests pass their own.
  final Future<Map<String, dynamic>> Function(String bookingId)? checkEligibility;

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
  // The check itself failed (offline): not the same as "not covered"
  bool _checkFailed = false;
  bool _isSubmitting = false;
  bool _isEligible = false;
  String? _ineligibleReason;
  int _daysRemaining = 30;

  String _selectedCategory = 'WORK_QUALITY_DEFECT';
  final _descriptionController = TextEditingController();
  String? _submittedClaimId;

  /// English names kept for the claim sent to the server; the screen shows [_categoryLabel].
  final Map<String, String> _categories = {
    'WORK_QUALITY_DEFECT': 'Work Quality Issue / Incomplete Fix',
    'RECURRING_PROBLEM': 'Same Issue Reoccurred',
    'DAMAGED_PART': 'Fitted Component / Part Defect',
    'WORKER_FOLLOWUP': 'Follow-Up Inspection Required',
    'OTHER': 'Other Quality Concern',
  };

  String _categoryLabel(String category) => switch (category) {
        'WORK_QUALITY_DEFECT' => tr('warranty_claim.cat_quality'),
        'RECURRING_PROBLEM' => tr('warranty_claim.cat_recurring'),
        'DAMAGED_PART' => tr('warranty_claim.cat_part'),
        'WORKER_FOLLOWUP' => tr('warranty_claim.cat_followup'),
        'OTHER' => tr('warranty_claim.cat_other'),
        _ => category,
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
    setState(() {
      _isLoading = true;
      _checkFailed = false;
    });
    try {
      final data = widget.checkEligibility != null
          ? await widget.checkEligibility!(widget.booking.id)
          : await ApiClient().get(
              '${ApiConfig.bookingById(widget.booking.id)}/warranty-eligibility',
            ) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _isEligible = data['isEligible'] == true;
        _daysRemaining = (data['daysRemaining'] as num?)?.toInt() ?? 0;
        _ineligibleReason = tr('warranty_claim.not_covered');
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isEligible = false;
        _checkFailed = true;
        _ineligibleReason = userMessage(e, fallbackKey: 'warranty_claim.could_not_check_your_warranty');
        _isLoading = false;
      });
    }
  }

  Future<void> _submitClaim() async {
    final desc = _descriptionController.text.trim();
    if (desc.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('warranty_claim.please_describe_the_issue_in'))),
      );
      return;
    }

    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final claim = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/customer/warranty-claims',
        body: {
          'bookingId': widget.booking.id,
          'issueCategory': _selectedCategory,
          'description': desc,
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submittedClaimId = claim['id'].toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: FixKaroDesignSystem.errorRose,
          content: Text(userMessage(e, fallbackKey: 'warranty_claim.could_not_submit_your_claim')),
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
                          tr('warranty_claim.30_day_fixkaro_guarantee'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          tr('warranty_claim.claim_free_re_inspection_rework'),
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
                Center(
                  child: FixKaroLoadingState(message: tr('warranty_claim.checking_warranty_eligibility')),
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
                        tr('warranty_claim.warranty_claim_registered'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: FixKaroDesignSystem.successGreen,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('warranty_claim.claim_reference', {'_submittedClaimId': _submittedClaimId}),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('warranty_claim.our_customer_protection_team_has'),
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
                    child: Text(tr('warranty_claim.done')),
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
                          _ineligibleReason ?? tr('warranty_claim.not_eligible'),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_checkFailed) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      key: const Key('warranty_retry'),
                      onPressed: _checkEligibility,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(tr('retry')),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(tr('warranty_claim.close')),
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
                        tr('warranty_claim.warranty_active_day_s_remaining', {'_daysRemaining': _daysRemaining}),
                        style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                Text(tr('warranty_claim.issue_category'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.category_outlined, color: FixKaroTheme.softFawn),
                  ),
                  items: _categories.entries.map((e) {
                    return DropdownMenuItem(
                      value: e.key,
                      child: Text(_categoryLabel(e.key), style: const TextStyle(fontSize: 13.5)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
                const SizedBox(height: 14),

                FixKaroInputField(
                  label: tr('warranty_claim.describe_the_problem'),
                  hintText: tr('warranty_claim.explain_the_recurrence_or_quality'),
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
                        : Text(tr('warranty_claim.submit_warranty_claim')),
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
