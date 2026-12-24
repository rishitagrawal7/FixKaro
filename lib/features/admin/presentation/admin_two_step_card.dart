import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/network/api_client.dart';
import '../data/admin_governance_repository.dart';

/// Two-step (authenticator app) enrolment for the signed-in staff account. Every role may use it,
/// so it is offered from the shell as well as from Governance, and shows the server's own refusals.
class AdminTwoStepCard extends StatefulWidget {
  const AdminTwoStepCard({super.key, this.repository});

  final AdminGovernanceRepository? repository;

  static Future<void> show(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Two-step verification'),
          content: const SizedBox(width: 480, child: SingleChildScrollView(child: AdminTwoStepCard())),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
        ),
      );

  @override
  State<AdminTwoStepCard> createState() => _AdminTwoStepCardState();
}

class _AdminTwoStepCardState extends State<AdminTwoStepCard> {
  late final AdminGovernanceRepository _repository = widget.repository ?? AdminGovernanceRepository();
  bool? _enabled; // null until the server has answered
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _words(Object e) => e is ApiException ? e.message : '$e';

  Future<void> _load() async {
    try {
      final status = await _repository.fetchTotpStatus();
      if (mounted) setState(() { _enabled = status['isEnabled'] == true; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = _words(e));
    }
  }

  Future<void> _toggle() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_enabled == true) {
        final code = await _askTotpCode(title: 'Turn off 2FA');
        if (code == null) return;
        await _repository.disableTotp(code: code);
        messenger.showSnackBar(const SnackBar(content: Text('2FA disabled')));
      } else {
        final res = await _repository.setupTotp();
        if (!mounted) return;
        // 2FA is active only after the first code is verified
        final code = await _askTotpCode(
          title: 'Set up 2FA',
          secret: res['secret']?.toString(),
          otpUri: res['otpUri']?.toString(),
        );
        if (code == null) return;
        await _repository.verifyTotp(code);
        messenger.showSnackBar(const SnackBar(content: Text('2FA is now active. You may be asked to sign in again.')));
      }
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_words(e))));
    }
  }

  Future<String?> _askTotpCode({required String title, String? secret, String? otpUri}) {
    var code = '';
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (otpUri != null) ...[
                    const Text('Scan this in your authenticator app:'),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(8),
                        child: QrImageView(data: otpUri, size: 180),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (secret != null) ...[
                    const Text('Or enter this key:'),
                    SelectableText(secret),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    key: const Key('totp_code_field'),
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
                    onChanged: (value) => setDialogState(() => code = value),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              key: const Key('totp_confirm_btn'),
              onPressed: code.length == 6 ? () => Navigator.of(ctx).pop(code) : null,
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled == true;
    return Card(
      child: ListTile(
        leading: Icon(enabled ? Icons.security : Icons.warning, color: enabled ? Colors.green : Colors.amber),
        title: const Text('TOTP Two-Factor Authentication'),
        subtitle: Text(_error ?? (_enabled == null ? 'Checking...' : enabled ? '2FA is active on your account.' : '2FA is currently disabled.')),
        trailing: ElevatedButton(
          key: const Key('btn_toggle_2fa'),
          onPressed: _error != null ? _load : (_enabled == null ? null : _toggle),
          child: Text(_error != null ? 'Retry' : enabled ? 'Disable' : 'Setup 2FA'),
        ),
      ),
    );
  }
}
