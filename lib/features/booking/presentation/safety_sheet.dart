import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/support_config.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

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
                title: Text('Safety', style: Theme.of(context).textTheme.titleLarge),
                subtitle: const Text('If you are in danger, call 112 first.'),
              ),
              ListTile(
                leading: const Icon(Icons.local_police_rounded, color: FixKaroDesignSystem.errorRose),
                title: const Text('Call 112 (police and ambulance)'),
                onTap: () => launchUrl(Uri(scheme: 'tel', path: '112')),
              ),
              ListTile(
                leading: const Icon(Icons.sos_rounded, color: FixKaroDesignSystem.errorRose),
                title: const Text('Alert the FixKaro safety team'),
                enabled: !_isSending,
                onTap: _alert,
              ),
              if (SupportConfig.supportPhone.isNotEmpty)
                const ListTile(
                  leading: Icon(Icons.support_agent_rounded),
                  title: Text('Call FixKaro support'),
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
