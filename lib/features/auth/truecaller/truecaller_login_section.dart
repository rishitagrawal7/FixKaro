import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/feature_flag_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import 'truecaller_fallback_dialog.dart';
import 'truecaller_login.dart';

/// "Continue with Truecaller", shown above or below the OTP login, which always stays.
/// Hidden only on web and iOS or while the flag is off. On Android with the flag on it is never hidden
/// silently: if Truecaller cannot be used the person is told, and the OTP option stays on the screen.
class TruecallerLoginSection extends StatefulWidget {
  const TruecallerLoginSection({
    super.key,
    required this.flow,
    required this.onSignedIn,
    this.showConsent = false,
    this.fallback = const UnavailableTruecallerFallback(),
  });

  final TruecallerLoginFlow flow;
  final VoidCallback onSignedIn;
  final TruecallerFallbackGateway fallback;

  /// Shows the terms line under the button, for screens whose own terms line only mentions the OTP.
  final bool showConsent;

  @override
  State<TruecallerLoginSection> createState() => _TruecallerLoginSectionState();
}

class _TruecallerLoginSectionState extends State<TruecallerLoginSection> {
  TruecallerSdkStatus? _status;
  bool _busy = false;
  bool _oneTapDeclined = false;
  String? _messageKey;

  /// After a 503 TRUECALLER_UNAVAILABLE the button waits this long (the server's Retry-After) before it can be tapped.
  int _waitSeconds = 0;
  Timer? _waitTimer;

  /// Without a Retry-After header, wait this long; never longer than [_maxWait].
  static const _defaultWait = 30;
  static const _maxWait = 300;

  void _startWait(int? seconds) {
    _waitTimer?.cancel();
    _waitSeconds = (seconds ?? _defaultWait).clamp(1, _maxWait);
    _waitTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _waitSeconds -= 1);
      if (_waitSeconds <= 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    FeatureFlagService.instance.removeListener(_onFlags);
    _waitTimer?.cancel();
    super.dispose();
  }

  bool get _supportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _flagOn => FeatureFlagService.instance.isEnabled(truecallerFlagKey, defaultValue: false);
  bool get _fallbackOn => FeatureFlagService.instance
      .isEnabled(truecallerFallbackFlagKey, defaultValue: false);

  Widget _fallbackChoice() => TextButton(
    key: const Key('choose_truecaller_fallback'),
    onPressed: _busy ? null : () async {
      if (!_fallbackOn) return;
      final signedIn = await showDialog<bool>(
        context: context,
        builder: (_) => TruecallerFallbackDialog(gateway: widget.fallback),
      );
      if (mounted && signedIn == true) widget.onSignedIn();
    },
    child: Text(tr('truecaller.fallback.choice')),
  );

  @override
  void initState() {
    super.initState();
    // On a cold start the flags arrive after this screen is up; start-up does not wait for them
    FeatureFlagService.instance.addListener(_onFlags);
    _askSdk();
  }

  bool _asked = false;

  void _askSdk() {
    if (_asked || !_supportedPlatform || !_flagOn) return;
    _asked = true;
    widget.flow.gateway.status().then((status) {
      if (mounted) setState(() => _status = status);
    });
  }

  void _onFlags() {
    if (!mounted) return;
    _askSdk();
    setState(() {});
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
        _oneTapDeclined = true;
        _messageKey = 'truecaller.cancelled';
      case TruecallerNoNetwork():
        _messageKey = 'truecaller.no_network';
      case TruecallerSdkFailed():
        _messageKey = 'truecaller.sdk_failure';
      case TruecallerNotInstalled():
        _oneTapDeclined = true;
        _messageKey = 'truecaller.not_available';
      case TruecallerRejected():
        _messageKey = 'truecaller.rejected';
      case TruecallerUnavailable():
        // Truecaller is down, not "could not verify you": say so, point to OTP, and wait before another try
        _messageKey = 'truecaller.unavailable';
        _startWait(outcome.retryAfterSeconds);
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
    if (!_supportedPlatform) return const SizedBox.shrink();
    if (!_flagOn) return _fallbackOn ? _fallbackChoice() : const SizedBox.shrink();
    final status = _status;
    if (status == null) return const SizedBox.shrink(); // still asking the SDK; nothing is claimed yet
    // Truecaller is not on this phone, or not usable: say so, and the OTP login is right there
    if (status == TruecallerSdkStatus.notUsable) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _note('truecaller.not_available', widgetKey: 'truecaller_unavailable_message'),
          if (_fallbackOn) _fallbackChoice(),
        ],
      );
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
          onPressed: (_busy || _waitSeconds > 0) ? null : _tap,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_waitSeconds > 0 ? Icons.hourglass_top_rounded : Icons.verified_user_outlined, size: 18),
          label: Text(_waitSeconds > 0 ? tr('truecaller.retry_in', {'seconds': _waitSeconds}) : tr('truecaller.button')),
        ),
        if (_fallbackOn && _oneTapDeclined) _fallbackChoice(),
        if (widget.showConsent) _note('truecaller.consent', widgetKey: 'truecaller_consent'),
        if (_messageKey != null) _note(_messageKey!, widgetKey: 'truecaller_error_message', color: FixKaroDesignSystem.errorRose),
      ],
    );
  }
}
