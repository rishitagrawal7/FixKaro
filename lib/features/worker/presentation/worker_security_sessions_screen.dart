import 'package:flutter/material.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerSecuritySessionsScreen extends StatefulWidget {
  const WorkerSecuritySessionsScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerSecuritySessionsScreen> createState() => _WorkerSecuritySessionsScreenState();
}

class _WorkerSecuritySessionsScreenState extends State<WorkerSecuritySessionsScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = false;
  bool _loadFailed = false;
  List<Map<String, dynamic>> _sessions = [];

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _isLoading = true);
    _loadFailed = false;
    try {
      _sessions = await _repository.fetchSessions(throwOnError: true);
    } catch (_) {
      // Offline: not "no other devices"
      _loadFailed = true;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _handleRevokeSession(String sessionId, String deviceName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('worker.security_sessions.log_out_device')),
        content: Text(tr('worker.security_sessions.are_you_sure_you', {'deviceName': deviceName})),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('worker.common.cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('worker.security_sessions.terminate_session')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.revokeSession(sessionId);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('worker.security_sessions.terminated_session_on_devicename', {'deviceName': deviceName}))),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('worker.security_sessions.failed_to_terminate_session')),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleRevokeAllOtherSessions() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('worker.security_sessions.log_out_all_other')),
        content: Text(tr('worker.security_sessions.this_will_immediately_disconnect')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('worker.common.cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('worker.security_sessions.log_out_others')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.revokeOtherSessions();
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('worker.security_sessions.logged_out_of_all')),
              backgroundColor: FixKaroDesignSystem.successGreen,
            ),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('worker.security_sessions.could_not_revoke_sessions')),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.security_sessions.active_devices_security')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
          ? LoadFailedView(onRetry: _loadSessions)
          : RefreshIndicator(
              onRefresh: _loadSessions,
              child: ListView(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                children: [
                  // Current Device Overview Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.phone_android_rounded, color: FixKaroDesignSystem.successGreen, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    tr('worker.security_sessions.this_device'),
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    tr('worker.security_sessions.active_now'),
                                    style: TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              SizedBox(height: 2),
                              Text(tr('worker.security_sessions.android_app_authorized_partner'), style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('worker.security_sessions.other_logged_in_devices', {'sessions': _sessions.length}),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (_sessions.isNotEmpty)
                        TextButton(
                          onPressed: _handleRevokeAllOtherSessions,
                          child: Text(tr('worker.security_sessions.log_out_all_others'), style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (_sessions.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: FixKaroEmptyState(
                        title: tr('worker.security_sessions.no_other_active_devices'),
                        description: tr('worker.security_sessions.your_fixkaro_technician_account'),
                      ),
                    )
                  else
                    ..._sessions.map((s) {
                      final sessionId = s['id']?.toString() ?? '';
                      final deviceName = s['device'] ?? s['userAgent'] ?? tr('worker.sessions.mobile_device');
                      final location = s['location'] ?? s['city'] ?? tr('worker.sessions.location_unknown');
                      final dateStr = s['lastActive'] ?? s['createdAt']?.toString().split('T').first ?? tr('worker.common.date_unknown');

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const Icon(Icons.devices_other_rounded, color: FixKaroTheme.softFawn),
                          title: Text(deviceName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          subtitle: Text(tr('worker.security_sessions.location_last_active_datestr', {'location': location, 'dateStr': dateStr}), style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                          trailing: IconButton(
                            icon: const Icon(Icons.logout_rounded, color: FixKaroDesignSystem.errorRose, size: 20),
                            tooltip: tr('worker.security_sessions.log_out_device_2'),
                            onPressed: () => _handleRevokeSession(sessionId, deviceName),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
