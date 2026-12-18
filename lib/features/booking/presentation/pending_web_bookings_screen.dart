import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';

/// The calls behind "Bookings to confirm", replaceable in tests.
abstract class WebHoldApi {
  Future<List<Map<String, dynamic>>> list();
  Future<void> confirm(String id);
  Future<void> reject(String id);
}

class HttpWebHoldApi implements WebHoldApi {
  @override
  Future<List<Map<String, dynamic>>> list() async =>
      ((await ApiClient().get(ApiConfig.webBookings)) as List).cast<Map<String, dynamic>>();

  @override
  Future<void> confirm(String id) async => ApiClient().post(ApiConfig.webBookingConfirm(id), body: <String, dynamic>{});

  @override
  Future<void> reject(String id) async => ApiClient().post(ApiConfig.webBookingReject(id), body: <String, dynamic>{});
}

/// Bookings asked for from a computer. Nothing is booked until the customer confirms here.
class PendingWebBookingsScreen extends StatefulWidget {
  const PendingWebBookingsScreen({super.key, this.api});

  final WebHoldApi? api;

  @override
  State<PendingWebBookingsScreen> createState() => _PendingWebBookingsScreenState();
}

class _PendingWebBookingsScreenState extends State<PendingWebBookingsScreen> {
  late final WebHoldApi _api = widget.api ?? HttpWebHoldApi();
  List<Map<String, dynamic>>? _holds;
  String? _messageKey;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final holds = await _api.list();
      if (mounted) setState(() => _holds = holds);
    } catch (_) {
      if (mounted) setState(() { _holds = const []; _messageKey = 'web_holds.failed'; });
    }
  }

  Future<void> _act(Future<void> Function() action, String doneKey) async {
    setState(() { _busy = true; _messageKey = null; });
    String key = doneKey;
    try {
      await action();
    } on ApiException catch (e) {
      key = e.code == 'HOLD_NOT_FOUND' ? 'web_holds.gone' : 'web_holds.failed';
    } catch (_) {
      key = 'web_holds.failed';
    }
    await _load();
    if (mounted) setState(() { _busy = false; _messageKey = key; });
  }

  String _when(Object? iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final holds = _holds;
    return Scaffold(
      appBar: AppBar(title: Text(tr('web_holds.title'))),
      body: holds == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_messageKey != null)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(tr(_messageKey!), key: const Key('web_holds_message'), style: const TextStyle(fontWeight: FontWeight.w600))),
                if (holds.isEmpty)
                  Text(tr('web_holds.empty'), key: const Key('web_holds_empty'), style: TextStyle(color: FixKaroTheme.mutedText))
                else
                  Text(tr('web_holds.warning'), style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                for (final hold in holds)
                  Card(
                    margin: const EdgeInsets.only(top: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final s in (hold['services'] as List? ?? const []))
                            Text(tr('web_holds.service_line', {'title': '${s['title']}', 'quantity': '${s['quantity']}'}), style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(_when(hold['scheduledStartTime'])),
                          Text(tr('web_holds.address_line', {'address': '${hold['address'] ?? ''}'})),
                          if (hold['paymentMethod'] != null) Text(tr('web_holds.payment_line', {'value': '${hold['paymentMethod']}'}), key: Key('web_hold_payment_${hold['id']}')),
                          if (hold['isExpress'] == true) Text(tr('web_holds.express'), key: Key('web_hold_express_${hold['id']}')),
                          if (hold['couponCode'] != null) Text(tr('web_holds.coupon_line', {'value': '${hold['couponCode']}'})),
                          if (hold['notes'] != null) Text(tr('web_holds.notes_line', {'value': '${hold['notes']}'})),
                          const SizedBox(height: 10),
                          FilledButton(
                            key: Key('web_hold_confirm_${hold['id']}'),
                            onPressed: _busy ? null : () => _act(() => _api.confirm('${hold['id']}'), 'web_holds.confirmed'),
                            child: Text(tr('web_holds.confirm')),
                          ),
                          TextButton(
                            key: Key('web_hold_reject_${hold['id']}'),
                            onPressed: _busy ? null : () => _act(() => _api.reject('${hold['id']}'), 'web_holds.rejected'),
                            child: Text(tr('web_holds.reject'), style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
