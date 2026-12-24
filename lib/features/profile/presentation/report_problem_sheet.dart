import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/config/app_version.dart';
import '../../../core/network/user_message.dart';
import '../../../core/services/crash_reporting_service.dart';
import '../../../core/services/localization_service.dart';
import '../../customer_web/data/support_repository.dart';

/// Sends an app problem as a normal customer support ticket. Says "sent" only when the server
/// accepted it; otherwise the sheet stays open with what was typed.
class ReportProblemSheet extends StatefulWidget {
  const ReportProblemSheet({super.key, this.submit});

  /// Tests pass their own.
  final Future<void> Function(String subject, String description)? submit;

  static Future<void> show(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => const ReportProblemSheet(),
      );

  @override
  State<ReportProblemSheet> createState() => _ReportProblemSheetState();
}

class _ReportProblemSheetState extends State<ReportProblemSheet> {
  final _controller = TextEditingController();
  /// One per sheet: a retry after a timeout must not open a second ticket.
  final _idempotencyKey = 'problem_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(0x7fffffff)}';
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _createTicket(String subject, String description) async {
    await CustomerSupportRepository.instance
        .createTicket(category: 'TECHNICAL', subject: subject, description: description, idempotencyKey: _idempotencyKey);
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = tr('problem.empty'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await (widget.submit ?? _createTicket)(tr('problem.subject', {'version': kAppVersion}), text);
    } catch (e, stack) {
      CrashReportingService.instance.recordError(e, stack, reason: 'Report a problem failed');
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = userMessage(e, fallbackKey: 'problem.not_sent');
      });
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(SnackBar(content: Text(tr('ticket.sent'))));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('problem.report'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('problem_description'),
              controller: _controller,
              maxLines: 4,
              maxLength: 2000,
              decoration: InputDecoration(labelText: tr('problem.describe'), errorText: _error, errorMaxLines: 3),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              key: const Key('problem_send'),
              onPressed: _sending ? null : _send,
              child: Text(tr('problem.send')),
            ),
          ],
        ),
      ),
    );
  }
}
