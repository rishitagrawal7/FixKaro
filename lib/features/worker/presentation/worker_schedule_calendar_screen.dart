import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerScheduleCalendarScreen extends StatefulWidget {
  const WorkerScheduleCalendarScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerScheduleCalendarScreen> createState() =>
      _WorkerScheduleCalendarScreenState();
}

class _WorkerScheduleCalendarScreenState
    extends State<WorkerScheduleCalendarScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = false;

  final Map<String, bool> _workingDays = {
    'Monday': true,
    'Tuesday': true,
    'Wednesday': true,
    'Thursday': true,
    'Friday': true,
    'Saturday': true,
    'Sunday': false,
  };

  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 18, minute: 0);

  @override
  void initState() {
    super.initState();
    _loadSchedule();
  }

  Future<void> _loadSchedule() async {
    setState(() => _isLoading = true);

    try {
      final res = await _repository.fetchSchedule();
      if (res != null && res['days'] is Map) {
        final days = res['days'] as Map<String, dynamic>;
        days.forEach((k, v) {
          if (_workingDays.containsKey(k) && v is bool) {
            _workingDays[k] = v;
          }
        });
      }
      // Saved hours too, or saving again would reset them to 09:00-18:00
      final start = _parseTime(res?['startTime']);
      final end = _parseTime(res?['endTime']);
      if (start != null) _startTime = start;
      if (end != null) _endTime = end;
    } catch (_) {
      // Fallback to defaults
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  static TimeOfDay? _parseTime(Object? value) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(value?.toString() ?? '');
    if (m == null) return null;
    final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) return null;
    return TimeOfDay(hour: h, minute: min);
  }

  Future<void> _saveSchedule() async {
    // Retry can be tapped on a snackbar after this screen has closed
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final saved = await _repository.updateWeeklySchedule({
        'days': _workingDays,
        'startTime': '${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}',
        'endTime': '${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}',
      });
      if (!mounted) return;
      if (!saved) {
        // Offline or refused: never a green "updated"
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            key: const Key('schedule_not_saved'),
            content: Text(tr('schedule.not_saved')),
            backgroundColor: FixKaroDesignSystem.errorRose,
            action: SnackBarAction(label: tr('retry'), textColor: Colors.white, onPressed: _saveSchedule),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.schedule_calendar.weekly_working_schedule_updated')),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.schedule_calendar.failed_to_update_schedule')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.schedule_calendar.working_schedule_availability')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('worker.schedule_calendar.daily_working_hours'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.access_time_rounded, size: 18),
                                label: Text(tr('worker.schedule_calendar.start_context', {'context': _startTime.format(context)})),
                                onPressed: () => _pickTime(true),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.access_time_filled_rounded, size: 18),
                                label: Text(tr('worker.schedule_calendar.end_context', {'context': _endTime.format(context)})),
                                onPressed: () => _pickTime(false),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('worker.schedule_calendar.working_days'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        ..._workingDays.keys.map(
                          (day) => SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(day),
                            value: _workingDays[day] ?? false,
                            onChanged: (val) {
                              setState(() => _workingDays[day] = val);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _saveSchedule,
                    child: Text(tr('worker.schedule_calendar.save_working_schedule')),
                  ),
                ],
              ),
            ),
    );
  }
}
