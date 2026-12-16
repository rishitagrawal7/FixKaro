import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import 'qr_login.dart';

/// Camera screen: scans the QR on the website, then asks the person to confirm.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null) return;
    final payload = QrPayload.parse(raw);
    if (payload == null) {
      setState(() => _error = tr('qr.scan_invalid'));
      return;
    }
    _handled = true;
    await _camera.stop();
    if (!mounted) return;
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => QrConfirmScreen(payload: payload)));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('qr.scan_title'))),
      body: Stack(
        children: [
          MobileScanner(
            controller: _camera,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('qr.scan_no_camera'), key: const Key('qr_scan_no_camera'), textAlign: TextAlign.center)),
            ),
          ),
          Positioned(
            left: 16, right: 16, bottom: 32,
            child: Text(_error ?? tr('qr.scan_hint'), key: const Key('qr_scan_hint'), textAlign: TextAlign.center, style: TextStyle(color: _error == null ? Colors.white : FixKaroDesignSystem.errorRose, fontWeight: FontWeight.w600, shadows: const [Shadow(blurRadius: 4)])),
          ),
        ],
      ),
    );
  }
}

/// What the person is asked to approve: the browser, a rough place, the time, and the number shown on the computer.
class QrConfirmScreen extends StatefulWidget {
  const QrConfirmScreen({super.key, required this.payload, this.api});

  final QrPayload payload;
  final QrAppApi? api;

  @override
  State<QrConfirmScreen> createState() => _QrConfirmScreenState();
}

class _QrConfirmScreenState extends State<QrConfirmScreen> {
  late final QrAppApi _api = widget.api ?? HttpQrAppApi();
  final _code = TextEditingController();
  Map<String, dynamic>? _preview;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _done = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _messageFor(Object e) {
    if (e is ApiException) {
      switch (e.code) {
        case 'QR_CODE_MISMATCH':
          return tr('qr.err_mismatch');
        case 'QR_LOCKED':
          return tr('qr.err_locked');
        case 'QR_INVALID_OR_EXPIRED':
          return tr('qr.err_expired');
      }
      if (e.statusCode == 0 || e.code == 'NO_INTERNET' || e.code == 'NETWORK_ERROR') return tr('err_offline');
    }
    return tr('qr.err_generic');
  }

  Future<void> _load() async {
    try {
      final data = await _api.preview(widget.payload);
      if (mounted) setState(() { _preview = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = _messageFor(e); _closed = e is ApiException && (e.code == 'QR_INVALID_OR_EXPIRED' || e.code == 'QR_LOCKED'); _loading = false; });
    }
  }

  Future<void> _approve() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _api.approve(widget.payload, _code.text.trim());
      if (mounted) setState(() { _done = true; _busy = false; });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _messageFor(e);
          _closed = e is ApiException && (e.code == 'QR_INVALID_OR_EXPIRED' || e.code == 'QR_LOCKED');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(title: Text(tr('qr.confirm_title'))),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _done
                ? Center(child: Text(tr('qr.confirm_done'), key: const Key('qr_confirm_done'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (preview != null) ...[
                        _row(tr('qr.confirm_browser'), '${preview['browser']}', const Key('qr_confirm_browser')),
                        _row(tr('qr.confirm_location'), '${preview['location']}', const Key('qr_confirm_location')),
                        _row(tr('qr.confirm_time'), _time(preview['requestedAt']), const Key('qr_confirm_time')),
                        const SizedBox(height: 12),
                        Text(tr('qr.confirm_warning'), key: const Key('qr_confirm_warning'), style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                        const SizedBox(height: 16),
                        if (!_closed)
                          TextField(
                            key: const Key('qr_confirm_code'),
                            controller: _code,
                            keyboardType: TextInputType.number,
                            maxLength: 3,
                            decoration: InputDecoration(labelText: tr('qr.confirm_code_hint')),
                          ),
                      ],
                      if (_error != null)
                        Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('qr_confirm_error'), style: const TextStyle(color: FixKaroDesignSystem.errorRose))),
                      const Spacer(),
                      if (preview != null && !_closed)
                        FilledButton(key: const Key('qr_confirm_approve_btn'), onPressed: _busy ? null : _approve, child: Text(tr('qr.confirm_approve'))),
                      TextButton(key: const Key('qr_confirm_deny_btn'), onPressed: () => Navigator.of(context).pop(false), child: Text(tr('qr.confirm_deny'))),
                    ],
                  ),
      ),
    );
  }

  Widget _row(String label, String value, Key key) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: FixKaroTheme.mutedText))),
          Text(value, key: key, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );

  String _time(Object? iso) {
    final parsed = DateTime.tryParse('$iso')?.toLocal();
    if (parsed == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(parsed.hour)}:${two(parsed.minute)}';
  }
}
