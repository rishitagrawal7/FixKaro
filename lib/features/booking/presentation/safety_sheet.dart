import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/support_config.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/localization_service.dart';

/// Emergency help during a job.
Future<void> showSafetySheet(BuildContext context, {required String bookingId}) => showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafetySheet(bookingId: bookingId),
    );

class SafetySheet extends StatefulWidget {
  const SafetySheet({super.key, required this.bookingId, this.sendAlert, this.dial});

  final String bookingId;

  /// Sends the SOS and returns the incident id; tests pass their own. Default: POST /api/v1/customer/sos.
  final Future<String?> Function(String bookingId)? sendAlert;

  /// Opens the phone dialer; tests pass their own. Returns whether it opened.
  final Future<bool> Function(String number)? dial;

  @override
  State<SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends State<SafetySheet> {
  bool _isSending = false;
  String? _result;
  bool? _sent;

  static Future<String?> _postSos(String bookingId) async {
    final incident = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/customer/sos',
      body: {'bookingId': bookingId},
    ).timeout(const Duration(seconds: 20));
    return (incident is Map ? incident['incidentId'] : null)?.toString();
  }

  static Future<bool> _openDialer(String number) async {
    try {
      return await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {
      return false;
    }
  }

  /// Never silent: either a clear "sent" with what was sent, or a clear "not sent" with Retry and 112.
  Future<void> _alert() async {
    if (_isSending) return;
    setState(() {
      _isSending = true;
      _result = null;
      _sent = null;
    });
    String result;
    bool sent;
    try {
      final incidentId = await (widget.sendAlert ?? _postSos)(widget.bookingId);
      if (incidentId == null || incidentId.isEmpty) throw StateError('no incident id');
      result = tr('sos.sent', {'incidentId': incidentId, 'bookingId': widget.bookingId});
      sent = true;
    } catch (_) {
      result = tr('sos.not_sent');
      sent = false;
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _result = result;
      _sent = sent;
    });
  }

  Future<void> _call(String number) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final opened = await (widget.dial ?? _openDialer)(number);
    if (!opened) messenger?.showSnackBar(SnackBar(content: Text(tr('sos.dialer_failed', {'number': number}))));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(tr('safety.safety'), style: Theme.of(context).textTheme.titleLarge),
                subtitle: Text(tr('safety.if_you_are_in_danger')),
              ),
              ListTile(
                leading: const Icon(Icons.local_police_rounded, color: FixKaroDesignSystem.errorRose),
                title: Text(tr('safety.call_112_police_and_ambulance')),
                onTap: () => _call('112'),
              ),
              ListTile(
                key: const Key('sos_alert'),
                leading: _isSending
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sos_rounded, color: FixKaroDesignSystem.errorRose),
                title: Text(_isSending ? tr('sos.sending') : tr('safety.alert_the_fixkaro_safety_team')),
                enabled: !_isSending,
                onTap: _alert,
              ),
              if (SupportConfig.supportPhone.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.support_agent_rounded),
                  title: Text(tr('safety.call_fixkaro_support')),
                  onTap: SupportService.launchCall,
                ),
              if (_result != null)
                Container(
                  key: Key(_sent == true ? 'sos_sent' : 'sos_not_sent'),
                  margin: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (_sent == true ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_result!, style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (_sent == false) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                key: const Key('sos_retry'),
                                onPressed: _isSending ? null : _alert,
                                child: Text(tr('retry')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => _call('112'),
                                child: Text(tr('sos.call_112')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
}
