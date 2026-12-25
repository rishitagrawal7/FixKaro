import 'package:flutter/material.dart';

import '../../../core/network/user_message.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

class ReportIssueSheet extends StatefulWidget {
  final BookingModel booking;

  const ReportIssueSheet({
    super.key,
    required this.booking,
  });

  static Future<void> show(BuildContext context, BookingModel booking) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ReportIssueSheet(booking: booking),
    );
  }

  @override
  State<ReportIssueSheet> createState() => _ReportIssueSheetState();
}

class _ReportIssueSheetState extends State<ReportIssueSheet> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _followUpController = TextEditingController();

  String _selectedCategory = 'SERVICE_QUALITY';
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _descriptionError;
  List<Map<String, dynamic>> _existingDisputes = [];

  /// English names: sent to the server with the report.
  static const Map<String, String> _categories = {
    'SERVICE_QUALITY': 'Service Quality Issue',
    'WORK_NOT_COMPLETED': 'Work Not Completed',
    'DAMAGE': 'Damage or Property Issue',
    'BILLING': 'Billing / Overcharging',
    'WORKER_CONDUCT': 'Professional Conduct Issue',
    'OTHER': 'Other Complaint',
  };

  /// The same categories in the reader's language, for the screen.
  static String _categoryLabel(String category) => switch (category) {
        'SERVICE_QUALITY' => tr('report_issue.cat_quality'),
        'WORK_NOT_COMPLETED' => tr('report_issue.cat_incomplete'),
        'DAMAGE' => tr('report_issue.cat_damage'),
        'BILLING' => tr('report_issue.cat_billing'),
        'WORKER_CONDUCT' => tr('report_issue.cat_conduct'),
        'OTHER' => tr('report_issue.cat_other'),
        _ => category,
      };

  @override
  void initState() {
    super.initState();
    _loadDisputes();
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _descriptionController.dispose();
    _followUpController.dispose();
    super.dispose();
  }

  Future<void> _loadDisputes() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
      _errorMessage = null;
    });

    try {
      final disputes = await BookingRepository.instance
          .fetchCustomerDisputes(widget.booking.id, throwOnError: true);
      if (mounted) {
        setState(() {
          _existingDisputes = disputes;
          _isLoading = false;
        });
      }
    } catch (e) {
      // Unknown whether an issue was already reported: say so and offer Retry, not a blank new form
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _submitDispute() async {
    if (_isSubmitting) return;

    if (_selectedCategory == 'OTHER') {
      final customDesc = _descriptionController.text.trim();
      if (customDesc.isEmpty) {
        setState(() {
          _descriptionError = tr('report_issue.describe_issue');
        });
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _descriptionError = null;
    });

    try {
      final categoryLabel = _categories[_selectedCategory] ?? 'Complaint';
      final customDesc = _descriptionController.text.trim();
      final descriptionToSend = customDesc.isNotEmpty
          ? customDesc
          : 'Customer reported issue regarding $categoryLabel.';

      final res = await BookingRepository.instance.createCustomerDispute(
        bookingId: widget.booking.id,
        category: _selectedCategory,
        subject: categoryLabel,
        description: descriptionToSend,
      );

      if (mounted) {
        setState(() {
          _isSubmitting = false;
          if (res == null) _errorMessage = tr('report_issue.submit_failed');
        });

        if (res != null) {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.of(context).pop();
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                tr('report_issue.your_issue_has_been_reported'),
              ),
              backgroundColor: FixKaroDesignSystem.successGreen,
              duration: Duration(seconds: 4),
            ),
          );
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = userMessage(e);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = tr('report_issue.submit_failed');
        });
      }
    }
  }

  Future<void> _sendFollowUp(String ticketId) async {
    final text = _followUpController.text.trim();
    if (text.isEmpty || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final success = await BookingRepository.instance.addCustomerDisputeMessage(
        bookingId: widget.booking.id,
        ticketId: ticketId,
        messageText: text,
      );

      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });

        if (success) {
          _followUpController.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('report_issue.follow_up_message_added_to')),
              duration: Duration(seconds: 2),
            ),
          );
          _loadDisputes();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('report_issue.failed_to_add_message_please')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.report_problem_rounded,
                    color: FixKaroDesignSystem.warningAmber,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('report_issue.report_an_issue'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                tr('report_issue.service', {'service': widget.booking.service.name, 'formattedDate': widget.booking.formattedDate}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 20),
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_loadFailed)
                Padding(
                  key: const Key('report_issue_load_failed'),
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Text(tr('report_issue.load_failed'), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        key: const Key('report_issue_retry'),
                        onPressed: _loadDisputes,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(tr('retry')),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: _existingDisputes.isNotEmpty
                        ? _buildExistingDisputeView(_existingDisputes.first)
                        : _buildCreateDisputeForm(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExistingDisputeView(Map<String, dynamic> dispute) {
    final status = dispute['status'] as String? ?? 'OPEN';
    final category = dispute['category'] as String? ?? '';
    final subject = dispute['subject'] as String? ?? tr('report_issue.dispute_ticket');
    final description = dispute['description'] as String? ?? '';
    final ticketId = dispute['id'] as String? ?? '';
    final messages = (dispute['messages'] as List<dynamic>? ?? [])
        .map((m) => m as Map<String, dynamic>)
        .toList();

    final isClosed = status.toUpperCase() == 'RESOLVED' ||
        status.toUpperCase() == 'CLOSED';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.softSand,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
            border: Border.all(color: FixKaroDesignSystem.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _categoryLabel(category),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: FixKaroTheme.carbonBlack,
                    ),
                  ),
                  FixKaroStatusBadge(
                    label: ticketStatusLabel(status),
                    color: isClosed
                        ? FixKaroDesignSystem.successGreen
                        : FixKaroDesignSystem.warningAmber,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                subject,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          tr('report_issue.support_thread', {'messages': messages.length}),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (messages.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              tr('report_issue.a_support_executive_will_review'),
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
            ),
          )
        else
          ...messages.map((msg) {
            final senderRole = msg['senderRole'] as String? ?? 'CUSTOMER';
            final text = msg['messageText'] as String? ?? '';
            final isSupport = senderRole.toUpperCase() != 'CUSTOMER';

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSupport
                    ? FixKaroDesignSystem.heroSurface
                    : FixKaroDesignSystem.cardSurface,
                borderRadius:
                    BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                border: Border.all(color: FixKaroDesignSystem.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isSupport
                            ? Icons.support_agent_rounded
                            : Icons.person_rounded,
                        size: 16,
                        color: FixKaroTheme.softFawn,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        switch (senderRole.toUpperCase()) {
                          'CUSTOMER' => tr('report_issue.you'),
                          'WORKER' => tr('report_issue.professional'),
                          _ => tr('report_issue.fixkaro_support'),
                        },
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(text, style: const TextStyle(fontSize: 13)),
                ],
              ),
            );
          }),
        if (!isClosed) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _followUpController,
                  decoration: InputDecoration(
                    hintText: tr('report_issue.add_follow_up_information'),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isSubmitting ? null : () => _sendFollowUp(ticketId),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(tr('report_issue.send')),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCreateDisputeForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius:
                    BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                border: Border.all(color: FixKaroDesignSystem.errorRose),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: FixKaroDesignSystem.errorRose, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: FixKaroDesignSystem.errorRose,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(tr('report_issue.issue_category'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: const Key('issue_category_dropdown'),
            initialValue: _selectedCategory,
            decoration: const InputDecoration(
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            items: _categories.entries.map((entry) {
              return DropdownMenuItem<String>(
                value: entry.key,
                child: Text(_categoryLabel(entry.key)),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedCategory = val;
                  if (val != 'OTHER') {
                    _descriptionController.clear();
                  }
                  _descriptionError = null;
                  _errorMessage = null;
                });
              }
            },
          ),
          if (_selectedCategory == 'OTHER') ...[
            const SizedBox(height: 14),
            Text(tr('report_issue.describe_your_issue'), style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            TextField(
              key: const Key('other_complaint_description_field'),
              controller: _descriptionController,
              minLines: 3,
              maxLines: 5,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: tr('report_issue.please_describe_what_went_wrong'),
                errorText: _descriptionError,
                contentPadding: const EdgeInsets.all(14),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_descriptionError != null) {
                  setState(() => _descriptionError = null);
                }
              },
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submitDispute,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(_isSubmitting ? tr('report_issue.submitting') : tr('report_issue.submit_report')),
            ),
          ),
        ],
      ),
    );
  }
}