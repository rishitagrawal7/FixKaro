import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerShiftTrackerScreen extends StatefulWidget {
  const WorkerShiftTrackerScreen({super.key});

  @override
  State<WorkerShiftTrackerScreen> createState() => _WorkerShiftTrackerScreenState();
}

class _WorkerShiftTrackerScreenState extends State<WorkerShiftTrackerScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _shiftData;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadShiftData();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  Future<void> _loadShiftData() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchShiftStatus();
    if (mounted) {
      setState(() {
        _shiftData = data;
        _isLoading = false;
      });
      final currentShift = data?['currentShift'] as Map<String, dynamic>?;
      if (currentShift != null && currentShift['isActive'] == true) {
        _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      } else {
        _timer?.cancel();
        _timer = null;
      }
    }
  }

  String _formatElapsed(DateTime startTime, {int subtractBreakMinutes = 0}) {
    final now = DateTime.now();
    final diff = now.difference(startTime);
    final totalSeconds = (diff.inSeconds - (subtractBreakMinutes * 60)).clamp(0, 86400);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Work Shift & Attendance'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadShiftData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCurrentShiftCard(),
                      const SizedBox(height: 20),
                      _buildWeeklyAttendanceHistory(),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildCurrentShiftCard() {
    final currentShift = _shiftData?['currentShift'] as Map<String, dynamic>?;
    final isActive = currentShift != null && currentShift['isActive'] == true;
    final isOnBreak = currentShift != null && currentShift['isOnBreak'] == true;

    DateTime? startTime;
    if (currentShift?['shiftStartTime'] != null) {
      startTime = DateTime.tryParse(currentShift!['shiftStartTime']);
    }

    final totalBreakMinutes = (currentShift?['totalBreakMinutes'] as int?) ?? 0;

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isActive
                          ? (isOnBreak ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen)
                          : FixKaroTheme.mutedText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isActive
                        ? (isOnBreak ? 'ON BREAK' : 'ACTIVE WORK SHIFT')
                        : 'SHIFT NOT STARTED',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: isActive
                          ? (isOnBreak ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.successGreen)
                          : FixKaroTheme.mutedText,
                    ),
                  ),
                ],
              ),
              if (startTime != null)
                Text(
                  'Started: ${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            startTime != null
                ? _formatElapsed(startTime, subtractBreakMinutes: totalBreakMinutes)
                : '00:00:00',
            style: const TextStyle(
              fontSize: 42,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
              color: FixKaroTheme.carbonBlack,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isActive
                ? (isOnBreak ? 'Break time accumulating' : 'Active working time recorded')
                : 'Ready for today\'s operational work',
            style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.cardSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Column(
                    children: [
                      const Text('Total Break', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      Text(
                        '${totalBreakMinutes}m',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.cardSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: Column(
                    children: [
                      const Text('Jobs Today', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                      const SizedBox(height: 4),
                      Text(
                        '${currentShift?['jobsCompleted'] ?? 0}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: FixKaroDesignSystem.successGreen),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (!isActive)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Start Work Shift', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                onPressed: () async {
                  final ok = await _repository.startShift();
                  if (mounted) {
                    if (ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Work Shift started! You are now online for jobs.')),
                      );
                      _loadShiftData();
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Failed to start shift.')),
                      );
                    }
                  }
                },
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isOnBreak ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                      side: BorderSide(
                        color: isOnBreak ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: Icon(isOnBreak ? Icons.play_arrow_rounded : Icons.pause_rounded),
                    label: Text(isOnBreak ? 'End Break' : 'Take Break'),
                    onPressed: () async {
                      await _repository.toggleShiftBreak(isStartingBreak: !isOnBreak);
                      _loadShiftData();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.errorRose,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('End Shift'),
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('End Work Shift?'),
                          content: const Text('This will complete today\'s attendance session and set you offline.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('End Shift'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await _repository.endShift();
                        _loadShiftData();
                      }
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildWeeklyAttendanceHistory() {
    final weeklyList = (_shiftData?['weeklyHistory'] as List<dynamic>?) ?? [];

    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Weekly Shift History',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const Icon(Icons.history_rounded, size: 18, color: FixKaroTheme.mutedText),
            ],
          ),
          const SizedBox(height: 12),
          if (weeklyList.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text('No past completed shifts recorded this week.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
              ),
            )
          else
            ...weeklyList.map((shift) {
              final dateStr = shift['date'] ?? '';
              final startTime = shift['shiftStartTime'] != null ? DateTime.tryParse(shift['shiftStartTime']) : null;
              final endTime = shift['shiftEndTime'] != null ? DateTime.tryParse(shift['shiftEndTime']) : null;
              final breakMins = shift['totalBreakMinutes'] ?? 0;

              String durationStr = '-';
              if (startTime != null && endTime != null) {
                final diff = endTime.difference(startTime);
                final netMinutes = (diff.inMinutes - (breakMins as int)).clamp(0, 1440);
                durationStr = '${netMinutes ~/ 60}h ${netMinutes % 60}m';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 16, color: FixKaroTheme.softFawn),
                        const SizedBox(width: 8),
                        Text(dateStr, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      ],
                    ),
                    Text(
                      'Work: $durationStr (Break: ${breakMins}m)',
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
