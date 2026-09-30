import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerSecuritySessionsScreen extends StatefulWidget {
  const WorkerSecuritySessionsScreen({super.key});

  @override
  State<WorkerSecuritySessionsScreen> createState() => _WorkerSecuritySessionsScreenState();
}

class _WorkerSecuritySessionsScreenState extends State<WorkerSecuritySessionsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  List<Map<String, dynamic>> _sessions = [];

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _isLoading = true);
    try {
      _sessions = await _repository.fetchSessions();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _handleRevokeSession(String sessionId, String deviceName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Out Device'),
        content: Text('Are you sure you want to terminate the active session on $deviceName?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Terminate Session'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.revokeSession(sessionId);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Terminated session on $deviceName.')),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to terminate session. Please retry.'),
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
        title: const Text('Log Out All Other Devices'),
        content: const Text('This will immediately disconnect all other phones or browsers where your technician account is currently signed in.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log Out Others'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _repository.revokeOtherSessions();
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Logged out of all other devices successfully!'),
              backgroundColor: FixKaroDesignSystem.successGreen,
            ),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not revoke sessions. Please retry.'),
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
        title: const Text('Active Devices & Security'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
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
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'This Device',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    '(Active Now)',
                                    style: TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              SizedBox(height: 2),
                              Text('Android App • Authorized Partner', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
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
                        'Other Logged In Devices (${_sessions.length})',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (_sessions.isNotEmpty)
                        TextButton(
                          onPressed: _handleRevokeAllOtherSessions,
                          child: const Text('Log out all others', style: TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (_sessions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: FixKaroEmptyState(
                        title: 'No other active devices',
                        description: 'Your FixKaro technician account is only signed in on this current mobile device.',
                      ),
                    )
                  else
                    ..._sessions.map((s) {
                      final sessionId = s['id']?.toString() ?? '';
                      final deviceName = s['device'] ?? s['userAgent'] ?? 'Mobile Device';
                      final location = s['location'] ?? s['city'] ?? 'India';
                      final dateStr = s['lastActive'] ?? s['createdAt']?.toString().split('T').first ?? 'Recent';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const Icon(Icons.devices_other_rounded, color: FixKaroTheme.softFawn),
                          title: Text(deviceName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          subtitle: Text('$location • Last active: $dateStr', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                          trailing: IconButton(
                            icon: const Icon(Icons.logout_rounded, color: FixKaroDesignSystem.errorRose, size: 20),
                            tooltip: 'Log out device',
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
