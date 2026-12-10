import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminNotificationBellButton extends StatefulWidget {
  final AdminRepository repository;
  final void Function(String navSection, Map<String, dynamic>? filter) onNavigate;

  const AdminNotificationBellButton({
    super.key,
    required this.repository,
    required this.onNavigate,
  });

  @override
  State<AdminNotificationBellButton> createState() => _AdminNotificationBellButtonState();
}

class _AdminNotificationBellButtonState extends State<AdminNotificationBellButton> {
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _refreshCount();
  }

  Future<void> _refreshCount() async {
    try {
      final data = await widget.repository.fetchNotificationBell();
      if (mounted && data != null) {
        setState(() => _unreadCount = (data['unreadCount'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {}
  }

  void _openBellPanel() {
    showDialog(
      context: context,
      builder: (ctx) => _BellDialog(
        repository: widget.repository,
        onNavigate: (sec, filter) {
          Navigator.pop(ctx);
          widget.onNavigate(sec, filter);
        },
        onChanged: _refreshCount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          key: const Key('admin_notification_bell_btn'),
          tooltip: 'Platform Alerts & Preferences',
          icon: const Icon(Icons.notifications_outlined, color: Color(0xFF9CA3AF), size: 20),
          onPressed: _openBellPanel,
        ),
        if (_unreadCount > 0)
          Positioned(
            right: 6,
            top: 6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  _unreadCount > 99 ? '99+' : '$_unreadCount',
                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BellDialog extends StatefulWidget {
  final AdminRepository repository;
  final void Function(String navSection, Map<String, dynamic>? filter) onNavigate;
  final VoidCallback onChanged;

  const _BellDialog({required this.repository, required this.onNavigate, required this.onChanged});

  @override
  State<_BellDialog> createState() => _BellDialogState();
}

class _BellDialogState extends State<_BellDialog> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _alerts = [];
  Map<String, dynamic> _prefs = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final bell = await widget.repository.fetchNotificationBell();
      final prefs = await widget.repository.fetchNotificationPreferences();
      if (mounted) {
        setState(() {
          _alerts = (bell?['alerts'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _prefs = prefs ?? {};
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF14151A),
      child: SizedBox(
        width: 520,
        height: 460,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  const Text('Alerts & Digest', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton(
                    onPressed: _alerts.isEmpty ? null : () async {
                      final ids = _alerts.map((a) => a['id'].toString()).toList();
                      await widget.repository.markAllBellAlertsRead(ids);
                      widget.onChanged();
                      _load();
                    },
                    child: const Text('Mark all read', style: TextStyle(color: Color(0xFFD5B572), fontSize: 12)),
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white54, size: 18), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            TabBar(
              controller: _tabs,
              labelColor: const Color(0xFFD5B572),
              unselectedLabelColor: Colors.white54,
              indicatorColor: const Color(0xFFD5B572),
              tabs: const [Tab(text: 'Alerts'), Tab(text: 'Preferences & Digest')],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                          const SizedBox(height: 8),
                          ElevatedButton(onPressed: _load, child: const Text('Retry')),
                        ]))
                      : TabBarView(
                          controller: _tabs,
                          children: [_buildAlertsList(), _buildPrefsTab()],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertsList() {
    if (_alerts.isEmpty) {
      return const Center(child: Text('All clear — no active alerts.', style: TextStyle(color: Colors.white54)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _alerts.length,
      itemBuilder: (ctx, i) {
        final a = _alerts[i];
        final isRead = a['isRead'] == true;
        return Card(
          color: isRead ? const Color(0xFF18191E) : const Color(0xFF1F2330),
          child: ListTile(
            leading: Icon(
              Icons.warning_amber_rounded,
              color: a['severity'] == 'CRITICAL' ? Colors.redAccent : Colors.amber,
            ),
            title: Text(a['title'] ?? '', style: TextStyle(color: Colors.white, fontWeight: isRead ? FontWeight.normal : FontWeight.bold, fontSize: 13)),
            subtitle: Text('${a['type']} · ${a['message'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
            trailing: isRead
                ? const Icon(Icons.done_all, color: Colors.green, size: 16)
                : IconButton(
                    icon: const Icon(Icons.mark_email_read_outlined, color: Color(0xFFD5B572), size: 18),
                    tooltip: 'Mark read',
                    onPressed: () async {
                      await widget.repository.markBellAlertRead(a['id'].toString());
                      widget.onChanged();
                      _load();
                    },
                  ),
            onTap: () async {
              await widget.repository.markBellAlertRead(a['id'].toString());
              widget.onChanged();
              widget.onNavigate(a['navSection']?.toString() ?? 'dashboard', a['filter'] as Map<String, dynamic>?);
            },
          ),
        );
      },
    );
  }

  Widget _buildPrefsTab() {
    final keys = [
      ['slaBreach', 'SLA Breach Alerts'],
      ['paymentFailed', 'Payment Failed Alerts'],
      ['lowRating', 'Low Rating Alerts'],
      ['cashOverLimit', 'Cash Over Limit Alerts'],
      ['kycPending', 'KYC Pending >24h Alerts'],
      ['refundPending', 'Refund Pending Approval'],
      ['dailyDigest', 'Daily Email Digest'],
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: keys.map((k) {
        final field = k[0];
        final label = k[1];
        return SwitchListTile(
          title: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
          value: _prefs[field] == true,
          activeColor: const Color(0xFFD5B572),
          onChanged: (v) async {
            setState(() => _prefs[field] = v);
            await widget.repository.updateNotificationPreferences({field: v});
          },
        );
      }).toList(),
    );
  }
}
