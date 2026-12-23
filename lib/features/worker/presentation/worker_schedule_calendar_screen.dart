import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

/// Day names by the server's dayOfWeek number (0 = Sunday ... 6 = Saturday); the keys of the screen's day map.
const scheduleDayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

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
  // Loading failed: the days and hours below would be defaults, not what is saved, so they are not shown
  bool _loadFailed = false;
  // Loaded, but nothing saved yet: the defaults are shown as a suggestion
  bool _nothingSaved = false;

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
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });

    try {
      final res = await _repository.fetchSchedule(throwOnError: true);
      // The server sends one row per day: {dayOfWeek: 0 = Sunday ... 6, isWorkingDay, startTime, endTime}
      final rows = (res?['weeklySchedules'] as List?)?.whereType<Map>().toList() ?? const <Map>[];
      _nothingSaved = rows.isEmpty;
      TimeOfDay? start, end;
      for (final row in rows) {
        final day = (row['dayOfWeek'] as num?)?.toInt();
        if (day == null || day < 0 || day > 6) continue;
        final name = scheduleDayNames[day];
        final working = row['isWorkingDay'] != false;
        _workingDays[name] = working;
        // One set of hours on this screen: take them from a working day (they are saved the same for all days)
        if (working) {
          start ??= _parseTime(row['startTime']);
          end ??= _parseTime(row['endTime']);
        }
      }
      if (start != null) _startTime = start;
      if (end != null) _endTime = end;
    } catch (_) {
      _loadFailed = true;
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
      // One request per day, the shape the server reads ({dayOfWeek, startTime, endTime, isWorkingDay});
      // "saved" only when every day was saved
      String hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      var saved = true;
      for (var day = 0; day < 7 && saved; day++) {
        saved = await _repository.updateWeeklySchedule({
          'dayOfWeek': day,
          'startTime': hhmm(_startTime),
          'endTime': hhmm(_endTime),
          'isWorkingDay': _workingDays[scheduleDayNames[day]] ?? false,
        });
      }
      if (saved) _nothingSaved = false;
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
          : _loadFailed
          ? Center(
              key: const Key('schedule_load_failed'),
              child: Padding(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                child: FixKaroEmptyState(
                  title: tr('schedule.load_failed'),
                  description: tr('common.check_internet'),
                  action: ElevatedButton.icon(
                    key: const Key('schedule_retry'),
                    onPressed: _loadSchedule,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(tr('retry')),
                  ),
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_nothingSaved)
                    Padding(
                      key: const Key('schedule_nothing_saved'),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(tr('schedule.not_set_yet'), style: const TextStyle(fontSize: 13)),
                    ),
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
