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
  const SafetySheet({super.key, required this.bookingId});

  final String bookingId;

  @override
  State<SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends State<SafetySheet> {
  bool _isSending = false;
  String? _result;

  Future<void> _alert() async {
    setState(() {
      _isSending = true;
      _result = null;
    });
    String result;
    try {
      final incident = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/customer/sos',
        body: {'bookingId': widget.bookingId},
      ) as Map<String, dynamic>;
      result = 'Our safety team has been alerted (${incident['incidentId']}).';
    } catch (_) {
      result = 'The alert could not be sent. Please call 112.';
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _result = result;
    });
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
                onTap: () => launchUrl(Uri(scheme: 'tel', path: '112')),
              ),
              ListTile(
                leading: const Icon(Icons.sos_rounded, color: FixKaroDesignSystem.errorRose),
                title: Text(tr('safety.alert_the_fixkaro_safety_team')),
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
                Padding(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  child: Text(_result!, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
      );
}
