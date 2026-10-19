import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerTimeTrackerScreen extends StatefulWidget {
  const WorkerTimeTrackerScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
  });

  final String jobId;
  final String taskNumber;

  @override
  State<WorkerTimeTrackerScreen> createState() => _WorkerTimeTrackerScreenState();
}

class _WorkerTimeTrackerScreenState extends State<WorkerTimeTrackerScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Timer? _ticker;

  String _status = 'NOT_STARTED';
  int _activeSeconds = 0;
  int _pausedSeconds = 0;
  List<dynamic> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadTracker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          if (_status == 'RUNNING') {
            _activeSeconds++;
          } else if (_status == 'PAUSED') {
            _pausedSeconds++;
          }
        });
      }
    });
  }

  Future<void> _loadTracker() async {
    setState(() => _isLoading = true);
    try {
      final t = await _repository.fetchJobTimeTracker(widget.jobId);
      if (mounted) {
        setState(() {
          _status = t['status'] ?? 'NOT_STARTED';
          _activeSeconds = t['activeSeconds'] ?? 0;
          _pausedSeconds = t['pausedSeconds'] ?? 0;
          _logs = t['logs'] ?? [];
          _isLoading = false;
        });
        if (_status == 'RUNNING' || _status == 'PAUSED') {
          _startTimer();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleAction(String action, {String? note}) async {
    try {
      final t = await _repository.recordJobTimeTrackerAction(widget.jobId, action, note: note);
      if (mounted) {
        setState(() {
          _status = t['status'] ?? action;
          _activeSeconds = t['activeSeconds'] ?? _activeSeconds;
          _pausedSeconds = t['pausedSeconds'] ?? _pausedSeconds;
          _logs = t['logs'] ?? _logs;
        });
        if (_status == 'RUNNING' || _status == 'PAUSED') {
          _startTimer();
        } else {
          _ticker?.cancel();
        }
      }
    } catch (_) {}
  }

  String _formatDuration(int totalSecs) {
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = totalSecs % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    if (_status == 'RUNNING') {
      statusColor = FixKaroDesignSystem.successGreen;
    } else if (_status == 'PAUSED') {
      statusColor = FixKaroDesignSystem.warningAmber;
    } else if (_status == 'COMPLETED') {
      statusColor = const Color(0xFF2563EB);
    } else {
      statusColor = FixKaroTheme.mutedText;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Job Time Tracker (#${widget.taskNumber})'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Live Timer Dial Card
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.cardSurface,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _status.replaceAll('_', ' '),
                            style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _formatDuration(_activeSeconds),
                          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, letterSpacing: 2),
                        ),
                        const Text('ACTIVE ON-SITE TIME', style: TextStyle(fontSize: 11, letterSpacing: 1, color: FixKaroTheme.mutedText)),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.pause_circle_outline, size: 16, color: FixKaroDesignSystem.warningAmber),
                            const SizedBox(width: 4),
                            Text('Paused Duration: ${_formatDuration(_pausedSeconds)}', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Controls
                  Row(
                    children: [
                      if (_status == 'NOT_STARTED')
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.successGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _handleAction('START'),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Start Service Timer', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      if (_status == 'RUNNING') ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: FixKaroDesignSystem.warningAmber,
                              side: const BorderSide(color: FixKaroDesignSystem.warningAmber),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _handleAction('PAUSE', note: 'Technician pause break'),
                            icon: const Icon(Icons.pause_rounded),
                            label: const Text('Pause Timer'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.successGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _handleAction('STOP', note: 'Service execution finalized'),
                            icon: const Icon(Icons.stop_rounded),
                            label: const Text('Stop & Complete'),
                          ),
                        ),
                      ],
                      if (_status == 'PAUSED') ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.successGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _handleAction('RESUME'),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Resume Work'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _handleAction('STOP'),
                            icon: const Icon(Icons.stop_rounded),
                            label: const Text('Finish Job'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Timestamp Audit Logs
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Duration Evidence & Timestamps', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 12),
                        if (_logs.isEmpty)
                          const Text('No timestamps recorded yet. Start the timer when work begins.', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText))
                        else
                          ..._logs.map((log) {
                            final act = log['action'] ?? '';
                            final ts = log['timestamp'] != null ? log['timestamp'].toString().split('T').last.substring(0, 8) : '';
                            final note = log['note'];

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.access_time_filled_rounded, size: 16, color: FixKaroTheme.softFawn),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('$act at $ts', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                        if (note != null && note.isNotEmpty)
                                          Text(note, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
