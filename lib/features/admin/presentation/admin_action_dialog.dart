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

/// False, naming the box in a snackbar, when a number box does not hold a number. A blank or mistyped
/// value used to be swapped silently for a default. Negative numbers are refused unless the box is
/// named in [signed].
bool adminNumbersOk(
  BuildContext context, {
  Map<String, TextEditingController> whole = const {},
  Map<String, TextEditingController> decimal = const {},
  Set<String> signed = const {},
}) {
  String? problem(String label, num? value, String kind) {
    if (value == null || !value.isFinite) return '$label: enter $kind';
    return value < 0 && !signed.contains(label) ? '$label: cannot be negative' : null;
  }

  final bad = [
    for (final f in whole.entries) ?problem(f.key, int.tryParse(f.value.text.trim()), 'a whole number'),
    for (final f in decimal.entries) ?problem(f.key, double.tryParse(f.value.text.trim()), 'a number'),
  ];
  if (bad.isEmpty) return true;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(bad.join('. ')), backgroundColor: Colors.red));
  return false;
}

/// Reports a save. When the server drops something the admin entered, the success message gives way
/// to a warning that names it ([detail] still leads, for what the admin needs to know either way).
void showAdminSaved(ScaffoldMessengerState messenger, {String? success, String? detail, List<String> notKept = const []}) {
  if (notKept.isEmpty) {
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return;
  }
  final warning = 'Saved, but the server does not keep ${notKept.join(', ')} yet';
  messenger.showSnackBar(SnackBar(
    content: Text([?detail, warning].join('. ')),
    backgroundColor: Colors.orange.shade800,
    duration: const Duration(seconds: 8),
  ));
}

/// Paise as the rupees to put in a box: no paise are lost, and whole rupees stay short.
String rupeesText(num paise) => (paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2);

/// A server time in the device's own time zone, for example "Dec 28, 2026, 3:30 PM".
String adminLocalTime(BuildContext context, DateTime time) {
  final local = time.toLocal();
  final words = MaterialLocalizations.of(context);
  return '${words.formatShortDate(local)}, ${words.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

/// Date and time boxes for a booking's start. Nothing is chosen until the admin chooses it.
/// The admin routes check no notice period or hours; the 30 days match the server's default booking rule.
class AdminStartTimeFields extends StatefulWidget {
  const AdminStartTimeFields({super.key, required this.onChanged});

  /// Null until both a date and a time are picked. Local time.
  final ValueChanged<DateTime?> onChanged;

  @override
  State<AdminStartTimeFields> createState() => _AdminStartTimeFieldsState();
}

class _AdminStartTimeFieldsState extends State<AdminStartTimeFields> {
  DateTime? _date;
  TimeOfDay? _time;

  void _changed() {
    final d = _date, t = _time;
    widget.onChanged(d == null || t == null ? null : DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year, now.month, now.day + 30),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = picked);
    _changed();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 10, minute: 0));
    if (picked == null || !mounted) return;
    setState(() => _time = picked);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(
        key: const Key('admin_pick_date'),
        onPressed: _pickDate,
        icon: const Icon(Icons.calendar_today, size: 16),
        label: Text(_date == null ? 'Pick date *' : words.formatShortDate(_date!)),
      ),
      OutlinedButton.icon(
        key: const Key('admin_pick_time'),
        onPressed: _pickTime,
        icon: const Icon(Icons.schedule, size: 16),
        label: Text(_time == null ? 'Pick time *' : words.formatTimeOfDay(_time!)),
      ),
    ]);
  }
}

/// Why a picked start cannot be sent, or null.
String? adminStartTimeProblem(DateTime? start) {
  if (start == null) return 'Pick the date and time';
  return start.isAfter(DateTime.now()) ? null : 'That time has already passed. Pick a later one.';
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
