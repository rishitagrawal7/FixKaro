import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/feature_flag_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import 'truecaller_login.dart';

/// "Continue with Truecaller", shown above or below the OTP login, which always stays.
/// Hidden only on web and iOS or while the flag is off. On Android with the flag on it is never hidden
/// silently: if Truecaller cannot be used the person is told, and the OTP option stays on the screen.
class TruecallerLoginSection extends StatefulWidget {
  const TruecallerLoginSection({super.key, required this.flow, required this.onSignedIn, this.showConsent = false});

  final TruecallerLoginFlow flow;
  final VoidCallback onSignedIn;

  /// Shows the terms line under the button, for screens whose own terms line only mentions the OTP.
  final bool showConsent;

  @override
  State<TruecallerLoginSection> createState() => _TruecallerLoginSectionState();
}

class _TruecallerLoginSectionState extends State<TruecallerLoginSection> {
  TruecallerSdkStatus? _status;
  bool _busy = false;
  String? _messageKey;

  bool get _supportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _flagOn => FeatureFlagService.instance.isEnabled(truecallerFlagKey, defaultValue: false);

  @override
  void initState() {
    super.initState();
    if (_supportedPlatform && _flagOn) {
      widget.flow.gateway.status().then((status) {
        if (mounted) setState(() => _status = status);
      });
    }
  }

  Future<void> _tap() async {
    setState(() {
      _busy = true;
      _messageKey = null;
    });
    final outcome = await widget.flow.run();
    if (!mounted) return;
    switch (outcome) {
      case TruecallerSignedIn():
        setState(() => _busy = false);
        widget.onSignedIn();
        return;
      case TruecallerCancelled():
        _messageKey = 'truecaller.cancelled';
      case TruecallerNoNetwork():
        _messageKey = 'truecaller.no_network';
      case TruecallerSdkFailed():
        _messageKey = 'truecaller.sdk_failure';
      case TruecallerNotInstalled():
        _messageKey = 'truecaller.not_available';
      case TruecallerRejected():
        _messageKey = 'truecaller.rejected';
      case TruecallerNumberIsCustomer():
        _messageKey = 'truecaller.customer_number';
      case TruecallerNumberIsWorker():
        _messageKey = 'truecaller.worker_number';
    }
    setState(() => _busy = false);
  }

  Widget _note(String key, {required String widgetKey, Color? color}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          tr(key),
          key: Key(widgetKey),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: color ?? FixKaroTheme.mutedText),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!_supportedPlatform || !_flagOn) return const SizedBox.shrink();
    final status = _status;
    if (status == null) return const SizedBox.shrink(); // still asking the SDK; nothing is claimed yet
    // Truecaller is not on this phone, or not usable: say so, and the OTP login is right there
    if (status == TruecallerSdkStatus.notUsable) {
      return _note('truecaller.not_available', widgetKey: 'truecaller_unavailable_message');
    }
    if (status == TruecallerSdkStatus.error) {
      return _note('truecaller.sdk_failure', widgetKey: 'truecaller_unavailable_message');
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('continue_with_truecaller_btn'),
          onPressed: _busy ? null : _tap,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.verified_user_outlined, size: 18),
          label: Text(tr('truecaller.button')),
        ),
        if (widget.showConsent) _note('truecaller.consent', widgetKey: 'truecaller_consent'),
        if (_messageKey != null) _note(_messageKey!, widgetKey: 'truecaller_error_message', color: FixKaroDesignSystem.errorRose),
      ],
    );
  }
}
