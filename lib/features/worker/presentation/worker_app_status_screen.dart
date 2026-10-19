import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerAppStatusScreen extends StatefulWidget {
  const WorkerAppStatusScreen({super.key});

  @override
  State<WorkerAppStatusScreen> createState() => _WorkerAppStatusScreenState();
}

class _WorkerAppStatusScreenState extends State<WorkerAppStatusScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _statusData;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchAppStatus();
      setState(() {
        _statusData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('App Update & System Status'),
        actions: [
          IconButton(
            tooltip: 'Refresh Status',
            icon: const Icon(Icons.refresh),
            onPressed: _loadStatus,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _statusData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text('Unable to retrieve system status: $_error'),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadStatus, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final data = _statusData!;
    final clientVersion = data['currentClientVersion'] ?? '1.0.0';
    final latestVersion = data['latestVersion'] ?? '1.0.0';
    final minVersion = data['minimumSupportedVersion'] ?? '1.0.0';
    final isForceUpdate = data['isForceUpdateRequired'] == true;
    final isOptionalUpdate = data['isOptionalUpdateAvailable'] == true;
    final isMaintenance = data['isMaintenanceMode'] == true;
    final maintenanceMsg = data['maintenanceMessage'] ?? 'All services operational.';
    final releaseNotes = data['releaseNotes'] ?? 'Latest stability updates.';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // System Health Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isMaintenance
                ? Colors.red.shade50
                : (isForceUpdate ? Colors.orange.shade50 : Colors.green.shade50),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isMaintenance
                  ? Colors.red.shade300
                  : (isForceUpdate ? Colors.orange.shade300 : Colors.green.shade300),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isMaintenance
                    ? Icons.warning_amber_rounded
                    : (isForceUpdate ? Icons.system_update_alt : Icons.check_circle_outline),
                color: isMaintenance
                    ? Colors.red.shade800
                    : (isForceUpdate ? Colors.orange.shade800 : Colors.green.shade800),
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMaintenance
                          ? 'Scheduled Maintenance in Progress'
                          : (isForceUpdate ? 'Critical App Update Required' : 'FixKaro Systems Healthy'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: isMaintenance
                            ? Colors.red.shade900
                            : (isForceUpdate ? Colors.orange.shade900 : Colors.green.shade900),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      maintenanceMsg,
                      style: TextStyle(
                        fontSize: 13,
                        color: isMaintenance
                            ? Colors.red.shade900
                            : (isForceUpdate ? Colors.orange.shade900 : Colors.green.shade900),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Version Details Card
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Version Metadata',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Divider(height: 24),
                _buildRow('Installed App Version', 'v$clientVersion'),
                _buildRow('Latest Released Version', 'v$latestVersion'),
                _buildRow('Minimum Supported Version', 'v$minVersion'),
                _buildRow(
                  'Compatibility Status',
                  isForceUpdate ? 'OUTDATED (BLOCKED)' : 'SUPPORTED',
                  valueColor: isForceUpdate ? Colors.red : Colors.green,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Update Action Block
        if (isForceUpdate) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Action Required: Update Immediately',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your current version is below the backend security baseline. You cannot accept new jobs until updated.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  icon: const Icon(Icons.download),
                  label: const Text('Update Now (Play Store)'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Redirecting to Google Play Store...')),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ] else if (isOptionalUpdate) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.new_releases_outlined, color: Colors.blue.shade800),
                    const SizedBox(width: 8),
                    Text(
                      'New Version v$latestVersion Available',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('What\'s new: $releaseNotes', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.system_update),
                  label: const Text('Update FixKaro Worker App'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Opening update link...')),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // What's New & Release Highlights
        Card(
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Changelog & Improvements', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                Text(releaseNotes, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: valueColor ?? Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
