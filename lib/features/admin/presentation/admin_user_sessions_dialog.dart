import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

/// The calls behind the dialog, replaceable in tests. [kind] is 'customers' or 'workers'.
abstract class AdminSessionsApi {
  Future<List<Map<String, dynamic>>> list(String kind, String id);
  Future<void> revoke(String kind, String id, {String? sessionId, required String reason});
}

class HttpAdminSessionsApi implements AdminSessionsApi {
  @override
  Future<List<Map<String, dynamic>>> list(String kind, String id) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/$kind/$id/sessions');
    final data = res is Map<String, dynamic> && res.containsKey('data') ? res['data'] : res;
    return (data as List).cast<Map<String, dynamic>>();
  }

  @override
  Future<void> revoke(String kind, String id, {String? sessionId, required String reason}) async {
    await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/$kind/$id/sessions/revoke',
        body: {if (sessionId != null) 'sessionId': sessionId, 'reason': reason});
  }
}

/// "Sessions and devices" for one customer or professional, with sign-out of one device or all.
class AdminUserSessionsDialog extends StatefulWidget {
  const AdminUserSessionsDialog({super.key, required this.kind, required this.id, this.api});

  final String kind;
  final String id;
  final AdminSessionsApi? api;

  static Future<void> show(BuildContext context, {required String kind, required String id}) =>
      showDialog<void>(context: context, builder: (_) => AdminUserSessionsDialog(kind: kind, id: id));

  @override
  State<AdminUserSessionsDialog> createState() => _AdminUserSessionsDialogState();
}

class _AdminUserSessionsDialogState extends State<AdminUserSessionsDialog> {
  late final AdminSessionsApi _api = widget.api ?? HttpAdminSessionsApi();
  final _reason = TextEditingController();
  List<Map<String, dynamic>>? _sessions;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sessions = await _api.list(widget.kind, widget.id);
      if (mounted) setState(() => _sessions = sessions);
    } catch (e) {
      if (mounted) setState(() { _sessions = const []; _message = e is ApiException ? e.message : 'Could not load sessions.'; });
    }
  }

  Future<void> _revoke(String? sessionId) async {
    if (_reason.text.trim().length < 3) {
      setState(() => _message = 'Write a short reason first.');
      return;
    }
    setState(() { _busy = true; _message = null; });
    String result;
    try {
      await _api.revoke(widget.kind, widget.id, sessionId: sessionId, reason: _reason.text.trim());
      result = sessionId == null ? 'Signed out everywhere.' : 'That device is signed out.';
    } catch (e) {
      result = e is ApiException ? e.message : 'Could not sign out.';
    }
    await _load();
    if (mounted) setState(() { _busy = false; _message = result; });
  }

  @override
  Widget build(BuildContext context) {
    final sessions = _sessions;
    return AlertDialog(
      title: const Text('Sessions and devices'),
      content: SizedBox(
        width: 460,
        child: sessions == null
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(key: const Key('admin_session_reason'), controller: _reason, decoration: const InputDecoration(labelText: 'Reason (kept in the audit log)')),
                    if (sessions.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Not signed in anywhere.', key: Key('admin_sessions_empty'))),
                    for (final s in sessions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(s['clientKind'] == 'web' ? Icons.computer_rounded : Icons.phone_android_rounded),
                        title: Text('${s['deviceLabel']}'),
                        subtitle: Text('Signed in ${_day(s['signedInAt'])}, last used ${_day(s['lastUsedAt'])}'),
                        trailing: TextButton(
                          key: Key('admin_session_end_${s['sessionId']}'),
                          onPressed: _busy ? null : () => _revoke('${s['sessionId']}'),
                          child: const Text('Sign out'),
                        ),
                      ),
                    if (_message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message!, key: const Key('admin_session_message'))),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          key: const Key('admin_session_end_all'),
          onPressed: _busy || (sessions?.isEmpty ?? true) ? null : () => _revoke(null),
          child: const Text('Sign out everywhere', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }

  String _day(Object? iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '-';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }
}
