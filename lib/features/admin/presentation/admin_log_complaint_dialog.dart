import 'package:flutter/material.dart';
import '../data/admin_support_safety_repository.dart';

/// A complaint taken on the phone, on WhatsApp or in person. Returns true once it is saved.
class AdminLogComplaintDialog extends StatefulWidget {
  const AdminLogComplaintDialog({super.key, required this.repository});
  final AdminSupportSafetyRepository repository;

  @override
  State<AdminLogComplaintDialog> createState() => _AdminLogComplaintDialogState();
}

class _AdminLogComplaintDialogState extends State<AdminLogComplaintDialog> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _booking = TextEditingController();
  final _subject = TextEditingController();
  final _complaint = TextEditingController();
  final _notes = TextEditingController();
  // One key per dialog, so a second tap cannot file the complaint twice
  final _key = 'office-${DateTime.now().microsecondsSinceEpoch}';
  String _raisedBy = 'CUSTOMER';
  String _source = 'PHONE';
  String _category = 'SERVICE_QUALITY';
  String _priority = 'MEDIUM';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_phone, _booking, _subject, _complaint, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.repository.logComplaint({
        'raisedBy': _raisedBy,
        'phone': _phone.text.trim(),
        'source': _source,
        if (_booking.text.trim().isNotEmpty) 'booking': _booking.text.trim(),
        'category': _category,
        'priority': _priority,
        'subject': _subject.text.trim(),
        'complaint': _complaint.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        'idempotencyKey': _key,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  Widget _choice(String label, String value, Map<String, String> options, ValueChanged<String> onChanged) =>
      DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in options.entries) DropdownMenuItem(value: o.key, child: Text(o.value))],
        onChanged: (v) => setState(() => onChanged(v!)),
      );

  Widget _field(String label, TextEditingController controller, {int min = 0, int lines = 1}) => TextFormField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
        validator: (v) => (v ?? '').trim().length < min ? 'At least $min characters' : null,
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Log phone/WhatsApp complaint'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _choice('Raised by', _raisedBy, const {'CUSTOMER': 'Customer', 'WORKER': 'Professional'}, (v) => _raisedBy = v),
              _field('Their phone number', _phone, min: 10),
              _choice('Came in by', _source, const {'PHONE': 'Phone', 'WHATSAPP': 'WhatsApp', 'IN_PERSON': 'In person'}, (v) => _source = v),
              _field('Booking number (if any)', _booking),
              _choice('Type', _category, const {
                'SERVICE_QUALITY': 'Service quality', 'PAYMENT': 'Payment', 'BEHAVIOUR': 'Behaviour',
                'SOS': 'SOS / safety', 'OTHER': 'Other',
              }, (v) => _category = v),
              _choice('Priority', _priority, const {'LOW': 'Low', 'MEDIUM': 'Medium', 'HIGH': 'High', 'URGENT': 'Urgent'}, (v) => _priority = v),
              _field('Subject', _subject, min: 3),
              _field('What they said', _complaint, min: 5, lines: 3),
              _field('Office notes (they do not see these)', _notes, lines: 2),
              if (_error != null) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        ElevatedButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save complaint')),
      ],
    );
  }
}
