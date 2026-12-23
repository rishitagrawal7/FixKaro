import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/support_config.dart';
import '../design_system/fixkaro_design_system.dart';
import '../services/localization_service.dart';

/// Opens a URI (tel:, sms:, https://wa.me); returns whether the phone opened it.
typedef EmergencyLauncher = Future<bool> Function(Uri uri);

Future<bool> _launch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// A maps link to where the phone is, or null. Never asks for permission here and never waits long:
/// in an emergency the person must not be stuck behind a location prompt.
Future<String?> currentLocationLink() async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) return null;
    // The last known fix first: no wait in an emergency
    Position? pos = await Geolocator.getLastKnownPosition();
    if (pos == null) {
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 5)),
        ).timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    if (pos == null) return null;
    return 'https://maps.google.com/?q=${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}';
  } catch (_) {
    return null;
  }
}

/// The message the person sends to someone they trust; nothing is sent by FixKaro.
String emergencyShareText({String? locationLink, String? bookingRef}) => [
      tr('sos.share_message'),
      if (locationLink != null) tr('sos.share_location_line', {'link': locationLink}),
      if (bookingRef != null && bookingRef.isNotEmpty) tr('sos.share_booking_line', {'ref': bookingRef}),
    ].join('\n');

/// Honest emergency actions for both apps. FixKaro does not send help or alert anyone from here:
/// the person calls 112, calls FixKaro support, or shares their location with someone themselves.
/// Everything works offline (the dialer and the share sheet need no internet).
class EmergencyActions extends StatefulWidget {
  const EmergencyActions({
    super.key,
    this.bookingRef,
    this.launcher,
    this.locate,
    this.share,
    this.supportPhone,
    this.isOffline = false,
  });

  final String? bookingRef;
  final EmergencyLauncher? launcher;
  final Future<String?> Function()? locate;
  final Future<void> Function(String text)? share;

  /// Defaults to the number published in app config (or built in); empty means not set yet.
  final String? supportPhone;

  /// No internet: say so first. Calls still work.
  final bool isOffline;

  @override
  State<EmergencyActions> createState() => _EmergencyActionsState();
}

class _EmergencyActionsState extends State<EmergencyActions> {
  /// The number that could not be dialled, shown in large text so it can be dialled by hand.
  String? _failedNumber;
  String? _shareError;
  bool _sharedWithoutLocation = false;
  bool _sharing = false;

  Future<void> _dial(String number) async {
    // Digits and a leading + only: some dialers do not decode tel:+91%2080000
    final digits = number.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: digits.startsWith('+') ? '+${digits.substring(1).replaceAll('+', '')}' : digits.replaceAll('+', ''));
    final opened = await (widget.launcher ?? _launch)(uri);
    if (!mounted) return;
    setState(() => _failedNumber = opened ? null : number);
  }

  Future<void> _shareLocation() async {
    setState(() {
      _sharing = true;
      _shareError = null;
    });
    try {
      final link = await (widget.locate ?? currentLocationLink)();
      if (mounted) setState(() => _sharedWithoutLocation = link == null);
      final text = emergencyShareText(locationLink: link, bookingRef: widget.bookingRef);
      if (widget.share != null) {
        await widget.share!(text);
      } else {
        await SharePlus.instance.share(ShareParams(text: text));
      }
    } catch (_) {
      if (mounted) setState(() => _shareError = tr('sos.share_failed'));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final support = (widget.supportPhone ?? SupportConfig.supportPhone).trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isOffline)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tr('sos.offline_call_112'),
              key: const Key('sos_offline'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose),
            ),
          ),
        Text(
          tr('sos.honest_note'),
          key: const Key('sos_honest_note'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          key: const Key('sos_call_112'),
          style: ElevatedButton.styleFrom(
            backgroundColor: FixKaroDesignSystem.errorRose,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(64),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          icon: const Icon(Icons.call_rounded, size: 26),
          label: Text(tr('sos.call_112')),
          onPressed: () => _dial('112'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('sos_call_support'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.support_agent_rounded),
          label: Text(support.isEmpty ? tr('sos.support_not_set') : tr('sos.call_support', {'number': support})),
          onPressed: support.isEmpty ? null : () => _dial(support),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('sos_share_location'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: _sharing
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.share_location_rounded),
          label: Text(tr('sos.share_location')),
          onPressed: _sharing ? null : _shareLocation,
        ),
        if (_failedNumber != null)
          Container(
            key: const Key('sos_dial_error'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(tr('sos.dialer_failed_manual'), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                SelectableText(
                  _failedNumber!,
                  key: const Key('sos_manual_number'),
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 2),
                ),
              ],
            ),
          ),
        if (_sharedWithoutLocation && _shareError == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(tr('sos.share_no_location'), key: const Key('sos_share_no_location'), style: const TextStyle(fontSize: 12)),
          ),
        if (_shareError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_shareError!, key: const Key('sos_share_error'), style: const TextStyle(color: FixKaroDesignSystem.errorRose)),
          ),
      ],
    );
  }
}
