import 'package:flutter/material.dart';
import '../data/admin_money_hub_repository.dart';
import 'admin_action_dialog.dart';

String _rupees(dynamic paise) => paise is num ? '₹${(paise / 100).toStringAsFixed(2)}' : '₹—';
String _today() => DateTime.now().toIso8601String().split('T').first;

/// Red strip shown while the YouPI observer is silent, so UPI is hidden from customers.
/// Shows nothing otherwise, including to people who cannot see payments.
class YoupiObserverBanner extends StatefulWidget {
  const YoupiObserverBanner({super.key, required this.repository});
  final AdminMoneyHubRepository repository;

  @override
  State<YoupiObserverBanner> createState() => _YoupiObserverBannerState();
}

class _YoupiObserverBannerState extends State<YoupiObserverBanner> {
  bool _silent = false;
  bool _unknown = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.repository.fetchYoupiOverview();
      if (mounted) setState(() => _silent = data['observerSilent'] == true && data['blockedReason'] == null);
    } catch (_) {
      // Could not check: say so rather than hide a possible alert (TG-27)
      if (mounted) setState(() => _unknown = true);
    }
  }

  @override
  Widget build(BuildContext context) => _unknown
      ? Container(
          key: const Key('youpi_observer_unknown'),
          width: double.infinity,
          color: Colors.amber.shade100,
          padding: const EdgeInsets.all(8),
          child: const Text('Could not check the UPI observer status. Open the YouPI desk to check it.'),
        )
      : !_silent
      ? const SizedBox.shrink()
      : Container(
          key: const Key('youpi_observer_banner'),
          width: double.infinity,
          color: Colors.red.shade100,
          padding: const EdgeInsets.all(8),
          child: const Text('UPI observer is silent: UPI is hidden from customers. Check the observer phone and bank alerts.'),
        );
}

/// The YouPI pilot desk: kill switch, payments waiting, bank statement upload and the daily report.
class AdminYoupiDialog extends StatefulWidget {
  const AdminYoupiDialog({super.key, required this.repository});
  final AdminMoneyHubRepository repository;

  @override
  State<AdminYoupiDialog> createState() => _AdminYoupiDialogState();
}

class _AdminYoupiDialogState extends State<AdminYoupiDialog> {
  final _csv = TextEditingController();
  final _date = TextEditingController(text: _today());
  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _report;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _load() async {
    final data = await widget.repository.fetchYoupiOverview();
    if (mounted) setState(() => _overview = data);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _busy = true; _message = null; });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _message = adminErrorText(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _upload() => _run(() async {
        final result = await widget.repository.uploadYoupiStatement(_csv.text);
        _csv.clear();
        final skipped = (result['skipped'] as List?)?.length ?? 0;
        setState(() => _message = 'Added ${result['added']}, already uploaded ${result['alreadyUploaded']}, matched ${result['matched']}, unreadable $skipped');
      });

  Future<void> _showReport() => _run(() async {
        final report = await widget.repository.fetchYoupiReport(_date.text.trim());
        setState(() => _report = report);
      });

  Future<void> _confirm(Map<String, dynamic> payment) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _ConfirmForm(repository: widget.repository, payment: payment));
    if (saved == true) await _run(_load);
  }

  List<Widget> _state(Map<String, dynamic> o) {
    final blocked = o['blockedReason'];
    return [
      if (blocked != null) Text(blocked == 'FLAG_OFF' ? 'UPI is switched OFF.' : 'UPI cannot run here: $blocked', style: const TextStyle(color: Colors.redAccent)),
      if (blocked == null && o['observerSilent'] == true) const Text('Observer silent: UPI is hidden from customers.', style: TextStyle(color: Colors.redAccent)),
      Text('Used today ${_rupees(o['usedTodayPaise'])} of ${_rupees(o['dailyCapPaise'])} · per booking ${_rupees(o['perBookingCapPaise'])}'),
      Text('Last observer heartbeat: ${o['lastHeartbeatAt'] ?? 'never'}'),
      if (blocked != 'FLAG_OFF')
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton(
            key: const Key('youpi_kill_switch'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: _busy ? null : () => _run(() async { await widget.repository.killYoupi(); await _load(); }),
            child: const Text('Turn UPI off now'),
          ),
        ),
    ];
  }

  List<Widget> _pending(Map<String, dynamic> o) {
    final pending = ((o['pending'] as List?) ?? const []).cast<Map>();
    return [
      const Divider(),
      const Text('Waiting for money', style: TextStyle(fontWeight: FontWeight.bold)),
      if (pending.isEmpty) const Text('None'),
      for (final p in pending)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${_rupees(p['amountPaise'])} · ${p['bookingReference']}'),
          subtitle: Text(p['switchedToCash'] == true
              ? 'Customer switched to cash: if the money is in the bank, confirm it and refund if cash was also taken'
              : p['expired'] == true ? 'Expired: confirm only if the money is in the bank' : 'Open'),
          trailing: TextButton(onPressed: () => _confirm(Map<String, dynamic>.from(p)), child: const Text('Enter UTR')),
        ),
    ];
  }

  List<Widget> _reportLines(Map<String, dynamic> r) {
    final confirmed = (r['confirmed'] as Map?) ?? const {};
    final matched = (r['matched'] as Map?) ?? const {};
    final refunds = (r['refundsOwed'] as Map?) ?? const {};
    return [
      Text('Confirmed ${confirmed['count']} (${_rupees(confirmed['amountPaise'])}), matched to bank ${matched['count']} (${_rupees(matched['amountPaise'])})'),
      Text('Needs review today: ${r['needsReview']} · Refunds owed: ${refunds['count']} (${_rupees(refunds['amountPaise'])})'),
      const Text('Payments not on the bank statement:', style: TextStyle(fontWeight: FontWeight.bold)),
      for (final p in ((r['unmatchedPayments'] as List?) ?? const []).cast<Map>())
        Text('${p['bookingReference']} · ${_rupees(p['amountPaise'])} · UTR ${p['utr']} · ${p['confirmedOn']}'),
      const Text('Bank credits with no payment:', style: TextStyle(fontWeight: FontWeight.bold)),
      for (final c in ((r['unmatchedCredits'] as List?) ?? const []).cast<Map>())
        Text('${c['date']} · ${_rupees(c['amountPaise'])} · UTR ${c['utr']} · ${c['reason']}'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    return AlertDialog(
      title: const Text('UPI pilot (YouPI)'),
      content: SizedBox(
        width: 560,
        height: 480,
        child: ListView(children: [
          if (_message != null) Text(_message!, key: const Key('youpi_message')),
          if (overview == null) ...[if (_busy) const Center(child: CircularProgressIndicator())] else ...[..._state(overview), ..._pending(overview)],
          const Divider(),
          const Text('Bank statement (paste the CSV file)', style: TextStyle(fontWeight: FontWeight.bold)),
          TextField(key: const Key('youpi_csv'), controller: _csv, minLines: 3, maxLines: 6, decoration: const InputDecoration(hintText: 'Date,Narration,UTR,Credit')),
          Align(alignment: Alignment.centerLeft, child: ElevatedButton(onPressed: _busy ? null : _upload, child: const Text('Upload and match'))),
          const Divider(),
          Row(children: [
            Expanded(child: TextField(controller: _date, decoration: const InputDecoration(labelText: 'Report date (YYYY-MM-DD)'))),
            TextButton(onPressed: _busy ? null : _showReport, child: const Text('Daily report')),
          ]),
          if (_report != null) ..._reportLines(_report!),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
    );
  }
}

class _ConfirmForm extends StatefulWidget {
  const _ConfirmForm({required this.repository, required this.payment});
  final AdminMoneyHubRepository repository;
  final Map<String, dynamic> payment;

  @override
  State<_ConfirmForm> createState() => _ConfirmFormState();
}

class _ConfirmFormState extends State<_ConfirmForm> {
  final _utr = TextEditingController();
  final _vpa = TextEditingController();
  final _amount = TextEditingController();
  bool _late = false;
  bool _cashNotTaken = false;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    // Typed from the bank app rather than filled in, so the amount is really checked
    final rupees = double.tryParse(_amount.text.trim());
    if (rupees == null) {
      setState(() => _error = 'Enter the amount shown in the bank app');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await widget.repository.confirmYoupiPayment(widget.payment['paymentId'].toString(), {
        'utr': _utr.text.trim(),
        'payerVpa': _vpa.text.trim(),
        'amountPaise': (rupees * 100).round(),
        'acceptLate': _late,
        'cashNotTaken': _cashNotTaken,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = adminErrorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Confirm ${widget.payment['bookingReference']}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _utr, decoration: const InputDecoration(labelText: 'UTR from the bank app')),
            TextField(controller: _amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount received (₹, with paise)')),
            TextField(controller: _vpa, decoration: const InputDecoration(labelText: 'Payer UPI ID')),
            if (widget.payment['expired'] == true)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _late,
                title: const Text('Late payment: the money is in the bank'),
                onChanged: (v) => setState(() => _late = v ?? false),
              ),
            if (widget.payment['switchedToCash'] == true)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _cashNotTaken,
                title: const Text('The professional has not taken any cash'),
                onChanged: (v) => setState(() => _cashNotTaken = v ?? false),
              ),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: _saving ? null : _save, child: const Text('Confirm payment')),
        ],
      );
}
