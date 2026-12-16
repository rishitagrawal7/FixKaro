import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/feature_flag_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import 'qr_login.dart';

/// "Log in with QR code" on the website. Hidden while the server flag is off.
class WebQrLoginPanel extends StatefulWidget {
  const WebQrLoginPanel({super.key, required this.onSignedIn, this.controller});

  final VoidCallback onSignedIn;

  /// For tests.
  final QrWebLoginController? controller;

  @override
  State<WebQrLoginPanel> createState() => _WebQrLoginPanelState();
}

class _WebQrLoginPanelState extends State<WebQrLoginPanel> {
  late final QrWebLoginController _controller = widget.controller ?? QrWebLoginController();
  bool _open = false;

  bool get _flagOn => FeatureFlagService.instance.isEnabled(qrWebFlagKey, defaultValue: false);

  @override
  void initState() {
    super.initState();
    _controller.onChange = () {
      if (!mounted) return;
      setState(() {});
      if (_controller.state == QrWebState.signedIn) widget.onSignedIn();
    };
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _show() async {
    setState(() => _open = true);
    await _controller.start();
  }

  @override
  Widget build(BuildContext context) {
    if (!_flagOn) return const SizedBox.shrink();
    if (!_open) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          key: const Key('web_qr_login_btn'),
          onPressed: _show,
          icon: const Icon(Icons.qr_code_2_rounded, size: 18),
          label: Text(tr('qr.web_button')),
        ),
      );
    }
    final state = _controller.state;
    return Padding(
      key: const Key('web_qr_login_panel'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr('qr.web_title'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (state == QrWebState.failed)
            Text(tr('qr.web_failed'), key: const Key('web_qr_failed'), style: const TextStyle(color: FixKaroDesignSystem.errorRose))
          else if (state == QrWebState.expired)
            Column(children: [
              Text(tr('qr.web_expired'), key: const Key('web_qr_expired')),
              TextButton(key: const Key('web_qr_refresh_btn'), onPressed: _controller.start, child: Text(tr('qr.web_refresh'))),
            ])
          else if (_controller.qrData != null) ...[
            QrImageView(key: const Key('web_qr_image'), data: _controller.qrData!, size: 180),
            const SizedBox(height: 8),
            Text(tr('qr.web_code_label'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
            Text(_controller.matchCode ?? '', key: const Key('web_qr_match_code'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 6)),
            const SizedBox(height: 6),
            Text(tr('qr.web_steps'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
            const SizedBox(height: 4),
            Text(tr('qr.web_waiting'), style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
          ] else
            const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2)),
        ],
      ),
    );
  }
}
