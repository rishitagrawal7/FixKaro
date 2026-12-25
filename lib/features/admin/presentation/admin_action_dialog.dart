import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';

/// The server's own words for a failed admin action. When no answer came back the action may
/// still have happened, so it says so.
String adminErrorText(Object error) {
  if (error is! ApiException) return '$error';
  // The gateway's "no" is an answer, and NO_INTERNET means the request never left: neither is a lost reply
  final refused = const ['GATEWAY_ERROR', 'GATEWAY_UNVERIFIED', 'NO_INTERNET'].contains(error.code);
  return isResultUnknown(error) && !refused
      ? '${error.message} It may still have gone through: check the list before trying again.'
      : error.message;
}

/// Runs a money or destructive admin action. [success] is shown only when the call did not throw.
Future<bool> runAdminAction(
  BuildContext context,
  Future<void> Function() action, {
  required String failure,
  String? success,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text('$failure: ${adminErrorText(e)}'),
      backgroundColor: Colors.red,
      duration: const Duration(seconds: 8),
    ));
    return false;
  }
  if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
  return true;
}

/// Asks for the reason the server requires. Null when the admin backs out.
Future<String?> askAdminReason(
  BuildContext context, {
  required String title,
  String? body,
  String label = 'Reason',
  String confirmLabel = 'Confirm',
  int minLength = 1,
  int? maxLength,
  String initial = '',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(title, body, label, confirmLabel, minLength, maxLength, initial),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog(this.title, this.body, this.label, this.confirmLabel, this.minLength, this.maxLength, this.initial);
  final String title;
  final String? body;
  final String label;
  final String confirmLabel;
  final int minLength;
  final int? maxLength;
  final String initial;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  late final _reason = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _reason.text.trim();
    if (text.length < widget.minLength) {
      setState(() => _error = widget.minLength > 1
          ? '${widget.label}: at least ${widget.minLength} characters'
          : '${widget.label} is required');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.body != null) Text(widget.body!),
            TextField(
              key: const Key('admin_reason'),
              controller: _reason,
              maxLength: widget.maxLength,
              maxLines: 2,
              decoration: InputDecoration(labelText: '${widget.label} (required)', errorText: _error),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(key: const Key('admin_reason_confirm'), onPressed: _confirm, child: Text(widget.confirmLabel)),
        ],
      );
}
