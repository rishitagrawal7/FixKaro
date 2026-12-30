import 'package:flutter/material.dart';
import '../data/admin_money_hub_repository.dart';
import 'admin_action_dialog.dart';

/// Money to hand back on bookings paid in cash: what is owed, who paid it and when.
class AdminCashRefundsDialog extends StatefulWidget {
  const AdminCashRefundsDialog({super.key, required this.repository});
  final AdminMoneyHubRepository repository;

  @override
  State<AdminCashRefundsDialog> createState() => _AdminCashRefundsDialogState();
}

class _AdminCashRefundsDialogState extends State<AdminCashRefundsDialog> {
  List<Map<String, dynamic>>? _refunds;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repository.fetchCashRefunds();
      if (mounted) setState(() { _refunds = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _refunds = const []; _error = adminErrorText(e); });
    }
  }

  Future<void> _record() async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _OwedForm(repository: widget.repository));
    if (saved == true) await _load();
  }

  Future<void> _markPaid(Map<String, dynamic> refund) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PaidForm(repository: widget.repository, refundId: refund['id'].toString()),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final refunds = _refunds;
    return AlertDialog(
      title: const Text('Cash refunds'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: refunds == null
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                Expanded(
                  child: refunds.isEmpty
                      ? const Center(child: Text('No cash refunds recorded'))
                      : ListView(children: [
                          for (final r in refunds)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${r['amountPaise'] is num ? '₹${((r['amountPaise'] as num) / 100).toStringAsFixed(2)}' : '₹—'} · ${r['bookingReference'] ?? '—'}'),
                              subtitle: Text(r['status'] == 'PAID'
                                  ? '${r['reason']}\nPaid by ${r['paidByType']} on ${r['paidAt'].toString().split('T').first} · ${r['proofNote']}'
                                  : '${r['reason']}\nOwed to the customer'),
                              trailing: r['status'] == 'PAID'
                                  ? const Text('Paid')
                                  : TextButton(onPressed: () => _markPaid(r), child: const Text('Mark paid')),
                            ),
                        ]),
                ),
              ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        ElevatedButton(onPressed: _record, child: const Text('Record refund owed')),
      ],
    );
  }
}

class _OwedForm extends StatefulWidget {
  const _OwedForm({required this.repository});
  final AdminMoneyHubRepository repository;

  @override
  State<_OwedForm> createState() => _OwedFormState();
}

class _OwedFormState extends State<_OwedForm> {
  final _booking = TextEditingController();
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _utr = TextEditingController();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final rupees = double.tryParse(_amount.text.trim());
    if (_booking.text.trim().isEmpty || rupees == null || rupees <= 0 || _reason.text.trim().length < 5) {
      setState(() => _error = 'Enter the booking number, an amount and a reason');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.repository.recordCashRefund({
        'booking': _booking.text.trim(),
        'amountPaise': (rupees * 100).round(),
        'reason': _reason.text.trim(),
        if (_utr.text.trim().isNotEmpty) 'statementUtr': _utr.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = adminErrorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Record refund owed'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _booking, decoration: const InputDecoration(labelText: 'Booking number')),
            TextField(controller: _amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
            TextField(controller: _reason, decoration: const InputDecoration(labelText: 'Reason')),
            TextField(controller: _utr, decoration: const InputDecoration(labelText: 'Bank UTR (only for a wrong-amount UPI credit)')),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: _saving ? null : _save, child: const Text('Save')),
        ],
      );
}

class _PaidForm extends StatefulWidget {
  const _PaidForm({required this.repository, required this.refundId});
  final AdminMoneyHubRepository repository;
  final String refundId;

  @override
  State<_PaidForm> createState() => _PaidFormState();
}

class _PaidFormState extends State<_PaidForm> {
  final _date = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
  final _proof = TextEditingController();
  String _paidBy = 'ADMIN';
  bool _reimburse = false;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    try {
      await widget.repository.markCashRefundPaid(widget.refundId, {
        'paidBy': _paidBy,
        'paidOn': _date.text.trim(),
        'proofNote': _proof.text.trim(),
        'reimburseWorker': _paidBy == 'WORKER' && _reimburse,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = adminErrorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Mark refund paid'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: _paidBy,
              decoration: const InputDecoration(labelText: 'Who paid the customer'),
              items: const [
                DropdownMenuItem(value: 'ADMIN', child: Text('Office')),
                DropdownMenuItem(value: 'WORKER', child: Text('Professional')),
              ],
              onChanged: (v) => setState(() => _paidBy = v!),
            ),
            if (_paidBy == 'WORKER')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _reimburse,
                title: const Text("Add it back to the professional's earnings"),
                onChanged: (v) => setState(() => _reimburse = v ?? false),
              ),
            TextField(controller: _date, decoration: const InputDecoration(labelText: 'Date paid (YYYY-MM-DD)')),
            TextField(controller: _proof, decoration: const InputDecoration(labelText: 'Proof (UPI reference or note)')),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: _saving ? null : _save, child: const Text('Mark paid')),
        ],
      );
}
