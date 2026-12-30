import 'dart:async';
import '../services/worker_photo_service.dart';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../../profile/data/notification_repository.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import 'worker_job_receipt_screen.dart';
import 'worker_job_chat_screen.dart';
import 'worker_extra_work_quotes_screen.dart';
import 'worker_material_requests_screen.dart';
import 'worker_customer_no_show_screen.dart';
import '../services/worker_offline_sync_service.dart';
import '../services/worker_location_service.dart';
import '../services/worker_language_voice_service.dart';
import 'package:geolocator/geolocator.dart';
import 'widgets/worker_emergency_sheet.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/network/user_message.dart';
import '../../../core/network/api_client.dart';


class WorkerTaskDetailsScreen extends StatefulWidget {
  const WorkerTaskDetailsScreen({
    super.key,
    required this.taskId,
  });

  final String taskId;

  @override
  State<WorkerTaskDetailsScreen> createState() => _WorkerTaskDetailsScreenState();
}

class _WorkerTaskDetailsScreenState extends State<WorkerTaskDetailsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  final Set<String> _checkedChecklistItems = {};
  List<Map<String, dynamic>>? _serverChecklist;
  bool _isActionInProgress = false;
  bool _detailsLoading = true;
  bool _detailsFailed = false;

  @override
  void initState() {
    super.initState();
    _syncLocationTracking();
    _repository.tasksNotifier.addListener(_syncLocationTracking);
    _loadDetails();
  }

  /// The full job from the server (customer's notes, payment), then its checklist once it is this worker's.
  Future<void> _loadDetails() async {
    if (mounted && (!_detailsLoading || _detailsFailed)) {
      setState(() {
        _detailsLoading = true;
        _detailsFailed = false;
      });
    }
    WorkerTask? task;
    var failed = false;
    try {
      task = await _repository.fetchJobDetailsFromBackend(widget.taskId, throwOnError: true);
    } catch (_) {
      // A copy already on the phone is still shown
      failed = true;
      task = _repository.getTaskById(widget.taskId);
    }
    if (mounted) {
      setState(() {
        _detailsLoading = false;
        _detailsFailed = failed;
      });
    }
    if (mounted && task != null && task.status != WorkerTaskStatus.pending) await _loadServerChecklist();
  }

  Future<void> _loadServerChecklist() async {
    final items = await _repository.fetchJobChecklist(widget.taskId);
    if (mounted && items.isNotEmpty) {
      setState(() {
        _serverChecklist = items;
        for (final item in items) {
          if (item['completed'] == true) {
            _checkedChecklistItems.add(_checklistKey(item));
          }
        }
      });
    }
  }

  /// The server keys a checklist row on `itemKey`; `id` is only the row's own UUID (B-03).
  static String _checklistKey(Map<String, dynamic> item) =>
      (item['itemKey'] ?? item['id'] ?? item['title'])?.toString() ?? '';

  @override
  void dispose() {
    _repository.tasksNotifier.removeListener(_syncLocationTracking);
    WorkerLocationService.instance.stopTracking();
    super.dispose();
  }

  void _syncLocationTracking() {
    final task = _repository.getTaskById(widget.taskId);
    if (task != null && task.status == WorkerTaskStatus.onTheWay) {
      WorkerLocationService.instance.startTrackingForJob(task.id);
    } else {
      WorkerLocationService.instance.stopTracking();
    }
  }

  /// Explains a refused arrival. True when the worker chooses the reviewed override.
  Future<bool> _confirmArrivalOverride(BuildContext context, ApiException e) async {
    final v = WorkerLanguageVoiceService.instance;
    final overridable = e.code == 'NOT_AT_LOCATION' || e.code == 'LOCATION_REQUIRED';
    final metres = RegExp(r'(\d+)\s?m\b').firstMatch(e.message)?.group(1);
    final message = e.code == 'NOT_AT_LOCATION' && metres != null
        ? v.t('arrival_too_far').replaceAll('{m}', metres)
        : e.code == 'LOCATION_REQUIRED'
            ? v.t('arrival_no_gps')
            : e.message;
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(v.t('arrival_refused_title')),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(v.t('try_again'))),
          if (overridable)
            TextButton(
              key: const Key('arrival_override'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(v.t('arrival_override')),
            ),
        ],
      ),
    );
    return choice == true;
  }

  @override
  Widget build(BuildContext context) {

    return ValueListenableBuilder<List<WorkerTask>>(
      valueListenable: _repository.tasksNotifier,
      builder: (context, tasks, _) {
        final task = _repository.getTaskById(widget.taskId);

        if (task == null) {
          return Scaffold(
            appBar: AppBar(title: Text(tr('worker.task_details.task_details'))),
            body: _detailsLoading
                ? const Center(child: CircularProgressIndicator())
                : _detailsFailed
                    ? LoadFailedView(onRetry: _loadDetails)
                    : Center(
                        child: FixKaroEmptyState(
                          title: tr('worker.task_details.task_not_found'),
                          description: tr('worker.task_details.this_service_task_may'),
                        ),
                      ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              task.taskNumber,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: tr('worker.task_details.emergency_sos_alert'),
                icon: const Icon(Icons.emergency_rounded, color: FixKaroDesignSystem.errorRose),
                // Honest SOS: the same call 112 / support / share sheet as the home screen; nothing is sent
                onPressed: () => showWorkerEmergencySheet(context, bookingRef: task.taskNumber),
              ),
              IconButton(
                tooltip: tr('worker.task_details.copy_task_id'),
                icon: const Icon(Icons.copy_rounded, size: 20),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: task.taskNumber));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(tr('worker.task_details.task_reference_copied_to')),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Status & Overview Header
                            _buildStatusHeader(context, task),
                            const SizedBox(height: 16),

                            // 2. Client & Contact Information
                            _buildClientCard(context, task),
                            const SizedBox(height: 16),

                            // 3. Service Description Card
                            _buildServiceInfoCard(context, task),
                            const SizedBox(height: 16),

                            // 4. Location & Directions
                            _buildLocationCard(context, task),
                            const SizedBox(height: 16),

                            // 5. Completion Photos (if any)
                            if (task.photoUrls.isNotEmpty) ...[
                              _buildPhotosSection(context, task),
                              const SizedBox(height: 16),
                            ],

                            // 6. Service Execution Checklist (for active/in-progress jobs)
                            if (task.status == WorkerTaskStatus.inProgress ||
                                task.status == WorkerTaskStatus.onTheWay) ...[
                              _buildExecutionChecklistCard(context, task),
                              const SizedBox(height: 16),
                            ],

                            // 7. Daily-Use Job Tools (active or upcoming jobs)
                            if (task.status != WorkerTaskStatus.pending) ...[
                              _buildJobToolsSection(context, task),
                              const SizedBox(height: 16),
                            ],

                            // 8. Workflow Timeline & History
                            _buildTimelineSection(context, task),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Sticky Action Bottom Bar
                _buildActionBottomBar(context, task),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusHeader(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FixKaroStatusBadge(
                      label: task.status.label,
                      color: task.status.color,
                    ),
                    _buildSyncStatusBadge(task.id),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tr('worker.task_details.earnings_estimatedearnings', {'estimatedEarnings': task.estimatedEarnings.toStringAsFixed(0)}),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.successGreen,
                  ),
                ),
              ),
            ],
          ),
          _buildSyncFailureBanner(task.id),
          if (task.status == WorkerTaskStatus.onTheWay)
            _buildGpsTelemetryBanner(),
          _buildLifecycleProgressStepper(task.status),
          const SizedBox(height: 8),
          Text(
            task.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  task.category,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
              FixKaroStatusBadge(
                label: task.priority.label,
                color: task.priority.color,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGpsTelemetryBanner() {
    return ValueListenableBuilder<WorkerGpsTelemetry>(
      valueListenable: WorkerLocationService.instance.telemetryNotifier,
      builder: (context, telemetry, _) {
        final isLive = telemetry.isLive;
        final color = isLive
            ? FixKaroDesignSystem.successGreen
            : (telemetry.status == WorkerGpsStatus.gpsDisabled ||
                    telemetry.status == WorkerGpsStatus.permissionDenied ||
                    telemetry.status == WorkerGpsStatus.permissionDeniedForever
                ? FixKaroDesignSystem.errorRose
                : FixKaroDesignSystem.warningAmber);

        return Container(
          margin: const EdgeInsets.only(top: 8, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(
                isLive
                    ? Icons.gps_fixed_rounded
                    : (telemetry.status == WorkerGpsStatus.gpsDisabled
                        ? Icons.gps_off_rounded
                        : Icons.satellite_alt_rounded),
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      telemetry.statusDisplay,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    if (isLive && telemetry.lastSentAt != null)
                      Text(
                        tr('worker.task_details.last_sync', {'time': '${telemetry.lastSentAt!.hour.toString().padLeft(2, '0')}:${telemetry.lastSentAt!.minute.toString().padLeft(2, '0')}:${telemetry.lastSentAt!.second.toString().padLeft(2, '0')}'}),
                        style: const TextStyle(fontSize: 10, color: FixKaroTheme.mutedText),
                      ),
                  ],
                ),
              ),
              if (telemetry.status == WorkerGpsStatus.gpsDisabled ||
                  telemetry.status == WorkerGpsStatus.permissionDenied ||
                  telemetry.status == WorkerGpsStatus.permissionDeniedForever)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    if (telemetry.status == WorkerGpsStatus.gpsDisabled) {
                      Geolocator.openLocationSettings();
                    } else {
                      Geolocator.openAppSettings();
                    }
                  },
                  child: Text(tr('worker.task_details.enable'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLifecycleProgressStepper(WorkerTaskStatus currentStatus) {
    final steps = [
      (label: tr('worker.task_details.assigned'), active: currentStatus != WorkerTaskStatus.rejected),
      (label: tr('worker.task_details.travelling'), active: currentStatus == WorkerTaskStatus.onTheWay || currentStatus == WorkerTaskStatus.inProgress || currentStatus == WorkerTaskStatus.completed),
      (label: tr('worker.task_details.arrived'), active: currentStatus == WorkerTaskStatus.inProgress || currentStatus == WorkerTaskStatus.completed),
      (label: tr('worker.task_details.working'), active: currentStatus == WorkerTaskStatus.inProgress || currentStatus == WorkerTaskStatus.completed),
      (label: tr('worker.task_details.completed'), active: currentStatus == WorkerTaskStatus.completed),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: FixKaroDesignSystem.cardBorder.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(steps.length * 2 - 1, (index) {
              if (index.isOdd) {
                final prevIndex = index ~/ 2;
                final isPassed = steps[prevIndex + 1].active;
                return Expanded(
                  child: Container(
                    height: 2,
                    color: isPassed ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
                  ),
                );
              }
              final stepIndex = index ~/ 2;
              final step = steps[stepIndex];
              return Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: step.active ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
                ),
                child: Center(
                  child: Icon(
                    step.active ? Icons.check_rounded : Icons.circle,
                    size: 11,
                    color: step.active ? Colors.white : FixKaroTheme.mutedText,
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Row(
            children: steps.map((s) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    s.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: s.active ? FontWeight.bold : FontWeight.w500,
                      color: s.active ? FixKaroDesignSystem.carbonBlack : FixKaroTheme.mutedText,
                    ),
                  ),
                ),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildServiceInfoCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('worker.task_details.job_requirements'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            task.description,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
          if (task.customerNotes != null && task.customerNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              tr('worker.task_details.customer_notes'),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              task.customerNotes!.trim(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ],
          const Divider(height: 24),
          // The time moves under the date when both do not fit
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.event_rounded, size: 18, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 8),
                    Text(
                      tr('worker.task_details.date_day_month_year', {'day': task.scheduledDate.day, 'month': task.scheduledDate.month, 'year': task.scheduledDate.year}),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.access_time_rounded, size: 18, color: FixKaroTheme.mutedText),
                    const SizedBox(width: 8),
                    Text(
                      task.timeSlot,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (task.rejectReason != null) ...[
            const Divider(height: 24),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cancel_outlined, color: FixKaroDesignSystem.errorRose, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('worker.task_details.rejection_reason_rejectreason', {'rejectReason': task.rejectReason}),
                      style: const TextStyle(
                        color: FixKaroDesignSystem.errorRose,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (task.completionNotes != null) ...[
            const Divider(height: 24),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('worker.task_details.completion_notes_completionnotes', {'completionNotes': task.completionNotes}),
                      style: const TextStyle(
                        color: FixKaroDesignSystem.successGreen,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClientCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('worker.task_details.customer_details'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Icon(Icons.person_pin_rounded, color: FixKaroTheme.softFawn),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CircleAvatar(
                backgroundColor: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                child: Text(
                  task.clientName.isNotEmpty ? task.clientName[0] : 'C',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(task.clientName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WorkerJobChatScreen(
                        jobId: task.id,
                        clientName: task.clientName,
                        taskNumber: task.taskNumber,
                        isTerminal: task.status == WorkerTaskStatus.completed ||
                            task.status == WorkerTaskStatus.rejected,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.warning_amber_rounded, size: 20, color: FixKaroDesignSystem.warningAmber),
                tooltip: tr('worker.task_details.report_field_issue'),
                onPressed: () => _showJobIssueReportSheet(context, task),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExecutionChecklistCard(BuildContext context, WorkerTask task) {
    final defaultChecklist = [
      '1. Initial Diagnostic & Client Consultation',
      '2. Safety Inspection & Electrical/Pressure Verification',
      '3. Part / Spare Material Verification & Installation',
      '4. Final Service Performance & Quality Test',
      '5. Work Area Clean-up & Client Sign-off',
    ];

    final serverItems = _serverChecklist;
    final useServer = serverItems != null && serverItems.isNotEmpty;
    final checklistKeys = useServer
        ? serverItems.map(_checklistKey).toList()
        : defaultChecklist;
    // The English rows are the keys that are saved; the rows on screen are translated
    final checklistLabels = useServer
        ? serverItems.map((e) => e['title']?.toString() ?? e['id']?.toString() ?? '').toList()
        : [for (var i = 1; i <= defaultChecklist.length; i++) tr('worker.checklist.step_$i')];

    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('worker.task_details.service_execution_checklist'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tr('worker.task_details.checkedchecklistitems_checklistkeys_done', {'checkedChecklistItems': _checkedChecklistItems.length, 'checklistKeys': checklistKeys.length}),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: FixKaroTheme.softFawn,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...List.generate(checklistKeys.length, (idx) {
            final key = checklistKeys[idx];
            final label = checklistLabels[idx];
            final isChecked = _checkedChecklistItems.contains(key);
            return CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeColor: FixKaroDesignSystem.successGreen,
              title: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isChecked ? FontWeight.bold : FontWeight.normal,
                  decoration: isChecked ? TextDecoration.lineThrough : null,
                  color: isChecked ? FixKaroTheme.mutedText : FixKaroTheme.carbonBlack,
                ),
              ),
              value: isChecked,
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    _checkedChecklistItems.add(key);
                  } else {
                    _checkedChecklistItems.remove(key);
                  }
                });
                if (useServer) {
                  _repository.updateJobChecklistItem(task.id, key, completed: val == true);
                }
              },
            );
          }),
        ],
      ),
    );
  }

  void _showJobIssueReportSheet(BuildContext context, WorkerTask task) {
    // English values go to dispatch in the report; the screen shows them translated.
    final issueLabels = <String, String>{
      'Customer Unavailable at Address': 'worker.task_details.customer_unavailable_at_address',
      'Address / Gate Access Problem': 'worker.task_details.address_gate_access_problem',
      'Specialized Tool / Spare Part Missing': 'worker.task_details.specialized_tool_spare_part',
      'Safety / Worksite Hazard': 'worker.task_details.safety_worksite_hazard',
      'Price / Scope Dispute with Client': 'worker.task_details.price_scope_dispute_with',
    };
    final issueTypes = issueLabels.keys.toList();

    String selectedIssue = issueTypes[0];
    final notesController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(bottomCtx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.report_problem_rounded, color: FixKaroDesignSystem.warningAmber, size: 22),
                      SizedBox(width: 8),
                      Text(
                        tr('worker.task_details.report_field_job_issue'),
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(bottomCtx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr('worker.task_details.report_an_obstacle_for', {'taskNumber': task.taskNumber}),
                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                tr('worker.task_details.report_pauses_payouts'),
                style: const TextStyle(color: FixKaroDesignSystem.warningAmber, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: selectedIssue,
                decoration: InputDecoration(
                  labelText: tr('worker.task_details.select_issue_category'),
                  border: OutlineInputBorder(),
                ),
                items: issueTypes
                    .map((type) => DropdownMenuItem(value: type, child: Text(tr(issueLabels[type]!), style: const TextStyle(fontSize: 13))))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setSheetState(() => selectedIssue = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: tr('worker.task_details.additional_details'),
                  hintText: tr('worker.task_details.describe_the_situation_for'),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.warningAmber,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    // A report goes to support; it never takes the worker off the job
                    final notes = notesController.text.trim();
                    final messenger = ScaffoldMessenger.of(context);
                    final ticket = await _repository.createSupportTicket(
                      category: 'JOB_ISSUE',
                      priority: 'HIGH',
                      bookingId: task.id,
                      subject: 'Field issue: $selectedIssue (${task.taskNumber})',
                      description: notes.isNotEmpty ? notes : selectedIssue,
                    );
                    if (bottomCtx.mounted) Navigator.of(bottomCtx).pop();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(ticket != null
                            ? tr('worker.task_details.issue_reported_for_task', {'taskNumber': task.taskNumber})
                            : tr('worker.task_details.could_not_reach_server')),
                        backgroundColor: ticket != null ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.errorRose,
                      ),
                    );
                  },
                  child: Text(tr('worker.task_details.submit_field_issue_report')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('worker.task_details.service_location'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Icon(Icons.map_rounded, color: FixKaroTheme.softFawn),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            task.address,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(
            tr('worker.task_details.city_pincode', {'city': task.city, 'pincode': task.pincode}),
            style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(tr('worker.task_details.copy_address')),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(
                      text: tr('worker.task_details.address_city_pincode', {'address': task.address, 'city': task.city, 'pincode': task.pincode}),
                    ));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr('worker.task_details.full_address_copied_to')),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.directions_rounded, size: 16),
                  label: Text(tr('worker.task_details.get_directions')),
                  onPressed: () async {
                    final query = Uri.encodeComponent(
                      '${task.address}, ${task.city} ${task.pincode}',
                    );
                    // geo: URI opens Maps on Android; fallback to https Maps URL
                    final geoUri = Uri.parse('geo:0,0?q=$query');
                    final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
                    if (await canLaunchUrl(geoUri)) {
                      await launchUrl(geoUri, mode: LaunchMode.externalApplication);
                    } else if (await canLaunchUrl(webUri)) {
                      await launchUrl(webUri, mode: LaunchMode.externalApplication);
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tr('worker.task_details.could_not_open_maps')),
                            backgroundColor: FixKaroDesignSystem.errorRose,
                          ),
                        );
                      }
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

  Widget _buildPhotosSection(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('worker.task_details.verified_job_photos_photourls', {'photoUrls': task.photoUrls.length}),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Icon(Icons.photo_library_outlined, size: 18, color: FixKaroTheme.mutedText),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: task.photoUrls.asMap().entries.map((entry) {
                final index = entry.key;
                final url = entry.value;

                return GestureDetector(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => _FullScreenPhotoViewer(
                          photoUrls: task.photoUrls,
                          initialIndex: index,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    width: 80,
                    height: 80,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          url,
                          // 80 dp tile: decode small, not the full job photo
                          cacheWidth: (80 * MediaQuery.devicePixelRatioOf(context)).round(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: FixKaroTheme.softFawn.withValues(alpha: 0.1),
                            child: const Icon(Icons.broken_image_rounded, color: FixKaroTheme.mutedText),
                          ),
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return Container(
                              color: FixKaroTheme.softFawn.withValues(alpha: 0.05),
                              child: const Center(
                                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              ),
                            );
                          },
                        ),
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Icon(Icons.zoom_in_rounded, size: 12, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineSection(BuildContext context, WorkerTask task) {
    return FixKaroSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('worker.task_details.workflow_timeline'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 14),
          if (task.timeline.isEmpty)
            Text(
              tr('worker.task_details.no_status_events_recorded'),
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
            )
          else
            ...task.timeline.asMap().entries.map((entry) {
              final index = entry.key;
              final event = entry.value;
              final isLast = index == task.timeline.length - 1;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: event.status.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (!isLast)
                        Container(
                          width: 2,
                          height: 36,
                          color: FixKaroDesignSystem.cardBorder,
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                event.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                tr('worker.common.time_only', {'time': '${event.timestamp.hour.toString().padLeft(2, '0')}:${event.timestamp.minute.toString().padLeft(2, '0')}'}),
                                style: const TextStyle(
                                  color: FixKaroTheme.mutedText,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          if (event.description != null &&
                              event.description!.isNotEmpty)
                            Text(
                              event.description!,
                              style: const TextStyle(
                                color: FixKaroTheme.mutedText,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _buildJobToolsSection(BuildContext context, WorkerTask task) {
    final isActive = task.status == WorkerTaskStatus.inProgress ||
        task.status == WorkerTaskStatus.onTheWay;
    final isTerminal = task.status == WorkerTaskStatus.completed ||
        task.status == WorkerTaskStatus.rejected;

    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                const Icon(Icons.build_circle_outlined, size: 18, color: FixKaroTheme.softFawn),
                const SizedBox(width: 8),
                Text(
                  tr('worker.task_details.job_tools'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Extra Work Quotation ─────────────────────────────────────
          if (isActive) ...[
            _buildToolTile(
              context,
              icon: Icons.add_chart_rounded,
              iconColor: FixKaroDesignSystem.warningAmber,
              title: tr('worker.task_details.extra_work_quotation'),
              subtitle: tr('worker.task_details.quote_additional_work_customer'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => WorkerExtraWorkQuotesScreen(jobId: task.id, taskNumber: task.taskNumber)),
              ),
            ),
          ],

          // ── Material Request ──────────────────────────────────────────
          if (isActive) ...[
            const Divider(height: 1),
            _buildToolTile(
              context,
              icon: Icons.inventory_2_outlined,
              iconColor: const Color(0xFF10B981),
              title: tr('worker.task_details.material_request'),
              subtitle: tr('worker.task_details.request_parts_materials_approval'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => WorkerMaterialRequestsScreen(jobId: task.id, taskNumber: task.taskNumber)),
              ),
            ),
          ],

          // ── Customer No-Show ──────────────────────────────────────────
          if (!isTerminal) ...[
            const Divider(height: 1),
            _buildToolTile(
              context,
              icon: Icons.person_off_outlined,
              iconColor: FixKaroDesignSystem.errorRose,
              title: tr('worker.task_details.customer_no_show'),
              subtitle: tr('worker.task_details.verified_arrival_waiting_timer'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => WorkerCustomerNoShowScreen(jobId: task.id, taskNumber: task.taskNumber, customerName: task.clientName)),
              ),
            ),
          ],

          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildToolTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
      trailing: const Icon(Icons.chevron_right_rounded, size: 18, color: FixKaroTheme.mutedText),
      onTap: onTap,
    );
  }

  Widget _buildActionBottomBar(BuildContext context, WorkerTask task) {
    if (task.status == WorkerTaskStatus.completed ||
        task.status == WorkerTaskStatus.rejected) {
      return Container(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        decoration: const BoxDecoration(
          color: FixKaroDesignSystem.cardSurface,
          border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Cash for an unpaid job is confirmed here; the amount comes from the server
                if (task.status == WorkerTaskStatus.completed) ...[
                  _buildWorkflowButtons(context, task),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('view_receipt_button'),
                    icon: const Icon(Icons.receipt_long_rounded, size: 16),
                    label: Text(tr('worker.task_details.view_receipt')),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => WorkerJobReceiptScreen(bookingId: task.id)),
                    ),
                  ),
                ],
                Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  task.status == WorkerTaskStatus.completed
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: task.status.color,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  task.status == WorkerTaskStatus.completed
                      ? tr('worker.task_details.task_completed_settled')
                      : tr('worker.task_details.task_closed_rejected'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: task.status.color,
                  ),
                ),
              ],
            ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      decoration: const BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        border: Border(top: BorderSide(color: FixKaroDesignSystem.cardBorder)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _buildWorkflowButtons(context, task),
        ),
      ),
    );
  }

  Future<void> _acceptJob(BuildContext context, WorkerTask task) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isActionInProgress = true);
    try {
      final success = await _repository.acceptTask(task.id);
      if (!mounted) return;
      if (success) {
        NotificationRepository.instance.emitEvent(
          WorkerAcceptedEvent(task.id, task.title),
        );
        messenger.showSnackBar(
          SnackBar(content: Text(tr('worker.task_details.job_accepted_you_can'))),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(_repository.lastAcceptError ?? tr('worker.task_details.could_not_reach_server')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActionInProgress = false);
    }
  }

  Widget _buildWorkflowButtons(BuildContext context, WorkerTask task) {
    switch (task.status) {
      case WorkerTaskStatus.pending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: FixKaroDesignSystem.errorRose,
                  side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: _isActionInProgress ? null : () => _showRejectSheet(context, task),
                child: Text(WorkerLanguageVoiceService.instance.t('decline_job')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: _isActionInProgress
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(WorkerLanguageVoiceService.instance.t('accept_job')),
                onPressed: _isActionInProgress ? null : () => _acceptJob(context, task),
              ),
            ),
          ],
        );

      case WorkerTaskStatus.accepted when _repository.needsAcceptance(task):
        // PJ-05: an offer this phone has not accepted: Accept on top. The trip buttons stay below, so a job
        // that is already theirs (admin-assigned, or accepted on another phone) is never blocked by a 403
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('worker.task_details.offer_accept_note'),
              key: const Key('task_offer_note'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              key: const Key('task_accept_offer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.successGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: _isActionInProgress
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: Text(WorkerLanguageVoiceService.instance.t('accept_job')),
              onPressed: _isActionInProgress ? null : () => _acceptJob(context, task),
            ),
            const SizedBox(height: 8),
            _acceptedButtons(context, task),
          ],
        );

      case WorkerTaskStatus.accepted:
        return _acceptedButtons(context, task);
      default:
        return _otherWorkflowButtons(context, task);
    }
  }

  Widget _acceptedButtons(BuildContext context, WorkerTask task) {
    switch (task.status) {
      case WorkerTaskStatus.accepted:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF8B5CF6),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: _isActionInProgress
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.navigation_rounded, size: 18),
            label: Text(tr('worker.task_details.start_transit_on_the')),
            onPressed: _isActionInProgress
                ? null
                : () async {
                    setState(() => _isActionInProgress = true);
                    try {
                      final messenger = ScaffoldMessenger.of(context);
                      final success = await _repository.startTransit(task.id);
                      if (!mounted) return;
                      if (success) {
                        NotificationRepository.instance.emitEvent(
                          WorkerEnRouteEvent(task.id, task.title),
                        );
                        messenger.showSnackBar(
                          SnackBar(content: Text(tr('worker.task_details.status_updated_to_on'))),
                        );
                      } else {
                        // Refused by the server: say so, never silent (TG-25)
                        messenger.showSnackBar(SnackBar(
                          key: const Key('transit_refused'),
                          content: Text(_repository.lastActionError ?? tr('worker.task_details.could_not_reach_server')),
                          backgroundColor: FixKaroDesignSystem.errorRose,
                        ));
                      }
                    } finally {
                      if (mounted) setState(() => _isActionInProgress = false);
                    }
                  },
          ),
        ),
            // The server takes a job back only before the worker sets off
            TextButton(
              key: const Key('decline_assigned_job'),
              style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.errorRose, minimumSize: const Size.fromHeight(44)),
              onPressed: _isActionInProgress ? null : () => _showRejectSheet(context, task),
              child: Text(WorkerLanguageVoiceService.instance.t('decline_job')),
            ),
          ],
        );


      default:
        return const SizedBox.shrink();
    }
  }

  Widget _otherWorkflowButtons(BuildContext context, WorkerTask task) {
    switch (task.status) {
      case WorkerTaskStatus.onTheWay:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEC4899),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: _isActionInProgress
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.location_on_rounded, size: 18),
            label: Text(WorkerLanguageVoiceService.instance.t('arrived_at_location')),
            onPressed: _isActionInProgress
                ? null
                : () async {
                    setState(() => _isActionInProgress = true);
                    try {
                      Position? pos;
                      try {
                        pos = await Geolocator.getCurrentPosition(
                          locationSettings: const LocationSettings(
                            accuracy: LocationAccuracy.high,
                            timeLimit: Duration(seconds: 4),
                          ),
                        ).timeout(const Duration(seconds: 4));
                      } catch (e) {
                        debugPrint('Arrival: could not read GPS: $e');
                      }
                      pos ??= WorkerLocationService.instance.recentFix();
                      bool arrived;
                      try {
                        arrived = await _repository.arriveAtLocation(
                          task.id,
                          latitude: pos?.latitude,
                          longitude: pos?.longitude,
                          isMockLocation: pos?.isMocked,
                          accuracyMeters: pos?.accuracy,
                        );
                      } on ApiException catch (e) {
                        if (!context.mounted) return;
                        // Too far or no GPS: say why; an override is recorded and flagged for admin review
                        if (!await _confirmArrivalOverride(context, e)) return;
                        try {
                          arrived = await _repository.arriveAtLocation(
                            task.id,
                            latitude: pos?.latitude,
                            longitude: pos?.longitude,
                            manualOverride: true,
                            isMockLocation: pos?.isMocked,
                            accuracyMeters: pos?.accuracy,
                          );
                        } on ApiException {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('worker.task_details.step_refused'))),
                            );
                          }
                          return;
                        }
                      }
                      if (!context.mounted) return;
                      if (!arrived) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(_repository.lastActionError ??
                              tr('worker.task_details.could_not_reach_server'))),
                        );
                        return;
                      }
                      NotificationRepository.instance.emitEvent(
                        WorkerArrivedEvent(task.id, task.title),
                      );
                      _showStartJobOtpDialog(context, task);
                    } finally {
                      if (mounted) setState(() => _isActionInProgress = false);
                    }
                  },
          ),
        );

      case WorkerTaskStatus.inProgress:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.receipt_long_rounded, size: 16),
                label: Text(tr('worker.task_details.add_material_bill')),
                onPressed: () => _showMaterialExpenseSheet(context, task),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.successGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(WorkerLanguageVoiceService.instance.t('complete_service')),
                onPressed: () => _showCompletionSheet(context, task),
              ),
            ),
          ],
        );

      case WorkerTaskStatus.completed:
        return OutlinedButton.icon(
          key: const Key('confirm_cash_button'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.payments_rounded, size: 16),
          label: Text(tr('worker.task_details.confirm_cash_received')),
          onPressed: () => _promptCashCollection(task, announceNoneDue: true),
        );

      case WorkerTaskStatus.rejected:
      case WorkerTaskStatus.pending:
      case WorkerTaskStatus.accepted:
        return const SizedBox.shrink();
    }
  }

  /// Asks the worker to confirm cash for an unpaid job. The amount always comes from the server.
  bool _cashPromptOpen = false;

  Future<void> _promptCashCollection(WorkerTask task, {bool announceNoneDue = false}) async {
    // A second tap while the first is being checked or answered must not stack another dialog
    if (_cashPromptOpen) return;
    _cashPromptOpen = true;
    try {
      await _runCashPrompt(task, announceNoneDue: announceNoneDue);
    } finally {
      _cashPromptOpen = false;
    }
  }

  Future<void> _runCashPrompt(WorkerTask task, {bool announceNoneDue = false}) async {
    void notify(String text, {bool isError = false}) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: isError ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen,
        ),
      );
    }

    final int duePaise;
    try {
      duePaise = await _repository.fetchCashDuePaise(task.id);
    } catch (e) {
      debugPrint('WorkerTaskDetailsScreen: cash due check failed: $e');
      notify(tr('worker.task_details.could_not_check_payment'), isError: true);
      return;
    }
    if (!mounted) return;
    if (duePaise <= 0) {
      if (announceNoneDue) notify(tr('worker.task_details.no_cash_is_due'));
      return;
    }

    final amount = '₹${(duePaise / 100).toStringAsFixed(2)}';
    var entered = '';
    final receivedPaise = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final parsed = _cashPaise(entered);
          final matches = parsed == duePaise;
          return AlertDialog(
            scrollable: true,
            title: Text(tr('worker.task_details.collect_amount_in_cash', {'amount': amount})),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr('worker.task_details.this_booking_is_not', {'amount': amount})),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('worker_cash_amount'),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (value) => update(() => entered = value),
                  decoration: InputDecoration(
                    labelText: tr('worker.task_details.cash_amount_label'),
                    errorText: entered.trim().isNotEmpty && !matches
                        ? tr('worker.task_details.cash_amount_mismatch')
                        : null,
                    errorMaxLines: 3,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('worker.task_details.not_yet')),
              ),
              ElevatedButton(
                onPressed: matches ? () => Navigator.of(ctx).pop(parsed) : null,
                child: Text(tr('worker.task_details.cash_received')),
              ),
            ],
          );
        },
      ),
    );
    if (receivedPaise == null || !mounted) return;
    final ok = await _repository.confirmCashCollection(task.id, receivedPaise);
    notify(
      ok
          ? tr('worker.task_details.amount_cash_recorded', {'amount': amount})
          : (_repository.lastActionError ?? tr('worker.task_details.cash_was_not_recorded')),
      isError: !ok,
    );
  }


  int? _cashPaise(String amount) {
    final normalized = String.fromCharCodes(amount.trim().runes.map(
      (c) => c >= 0x0966 && c <= 0x096f ? c - 0x0966 + 0x30 : c,
    ));
    final match = RegExp(r'^([0-9]{1,9})(?:\.([0-9]{0,2}))?$').firstMatch(normalized);
    if (match == null) return null;
    return int.parse(match.group(1)!) * 100 +
        int.parse((match.group(2) ?? '').padRight(2, '0'));
  }

  void _showMaterialExpenseSheet(BuildContext context, WorkerTask task) {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('worker.task_details.add_spare_part_material'),
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('worker.task_details.attach_purchased_parts_e'),
                    style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: tr('worker.task_details.material_spare_part_description'),
                      hintText: tr('worker.task_details.e_g_2_5m'),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? tr('worker.task_details.please_enter_description') : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: tr('worker.common.amount'),
                      hintText: tr('worker.task_details.e_g_450'),
                      prefixText: '₹ ',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return tr('worker.task_details.please_enter_amount');
                      final numVal = double.tryParse(v.trim());
                      if (numVal == null || numVal <= 0) return tr('worker.earnings_payout.enter_a_valid_amount');
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;
                              setSheetState(() => isSubmitting = true);
                              final amt = double.tryParse(amountController.text.trim()) ?? 0.0;
                              final scaffoldMessenger = ScaffoldMessenger.of(context);
                              final success = await _repository.createJobExpense(
                                task.id,
                                amountInRupees: amt,
                                description: nameController.text.trim(),
                                category: 'SPARE_PARTS',
                              );

                              if (ctx.mounted) {
                                Navigator.of(ctx).pop();
                              }
                              if (success) {
                                scaffoldMessenger.showSnackBar(
                                  SnackBar(
                                    content: Text(tr('worker.task_details.material_expense_amt_added', {'amt': amt.toStringAsFixed(0)})),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                  ),
                                );
                              } else {
                                scaffoldMessenger.showSnackBar(
                                  SnackBar(
                                    content: Text(_repository.lastActionError ?? tr('worker.task_details.failed_to_add_material')),
                                    backgroundColor: FixKaroDesignSystem.errorRose,
                                  ),
                                );
                              }
                            },

                      child: isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(tr('worker.task_details.submit_expense_claim')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showRejectSheet(BuildContext context, WorkerTask task) {
    final reasonController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(bottomCtx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('worker.task_details.decline_task_tasknumber', {'taskNumber': task.taskNumber}),
                style: Theme.of(bottomCtx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  tr('worker.task_details.decline_reassignment'),
                  style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('worker.task_details.please_let_the_dispatch'),
                style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: InputDecoration(
                  hintText: tr('worker.task_details.e_g_heavy_traffic'),
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroDesignSystem.errorRose,
                  foregroundColor: Colors.white,
                ),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setSheetState(() => isSubmitting = true);
                        try {
                          final reason = reasonController.text.trim();
                          final declined = await _repository.rejectTask(
                            task.id,
                            reason.isNotEmpty ? reason : 'Declined by specialist',
                          );
                          if (!declined) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(_repository.lastActionError ?? tr('worker.task_details.could_not_reach_server')),
                                backgroundColor: FixKaroDesignSystem.errorRose,
                              ));
                            }
                            return;
                          }
                          if (bottomCtx.mounted) {
                            Navigator.of(bottomCtx).pop();
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('worker.task_details.task_tasknumber_declined', {'taskNumber': task.taskNumber}))),
                            );
                          }
                        } finally {
                          if (sheetCtx.mounted) {
                            setSheetState(() => isSubmitting = false);
                          }
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(tr('worker.task_details.submit_decline')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStartJobOtpDialog(BuildContext context, WorkerTask task) {
    final otpController = TextEditingController();
    bool isSubmitting = false;
    String? errorMessage;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.security_rounded, color: FixKaroDesignSystem.warningAmber, size: 22),
              const SizedBox(width: 8),
              Text(tr('worker.task_details.customer_job_otp'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('worker.task_details.ask_the_customer_for'),
                style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: otpController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 8),
                decoration: InputDecoration(
                  hintText: '••••',
                  counterText: '',
                  errorText: errorMessage,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(dialogCtx).pop(),
              child: Text(tr('worker.common.cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.softFawn,
                foregroundColor: Colors.white,
              ),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final otp = otpController.text.trim();
                      if (otp.length != 4) {
                        setDialogState(() => errorMessage = tr('worker.task_details.enter_4_digit_otp'));
                        return;
                      }

                      setDialogState(() {
                        isSubmitting = true;
                        errorMessage = null;
                      });

                      final messenger = ScaffoldMessenger.of(context);
                      final success = await _repository.startTask(task.id, startJobOtp: otp);
                      if (!dialogCtx.mounted) return;

                      if (success) {
                        Navigator.of(dialogCtx).pop();
                        NotificationRepository.instance.emitEvent(
                          JobStartedEvent(task.id, task.title),
                        );
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(tr('worker.task_details.otp_verified_successfully_work')),
                            backgroundColor: FixKaroDesignSystem.successGreen,
                          ),
                        );
                      } else {
                        setDialogState(() {
                          isSubmitting = false;
                          errorMessage = _repository.lastActionError ?? tr('worker.task_details.invalid_otp_please_verify');
                        });
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(tr('worker.task_details.verify_start')),
            ),
          ],
        ),
      ),
    );
  }

  void _showCompletionSheet(BuildContext context, WorkerTask task) {
    final notesController = TextEditingController();
    final pinController = TextEditingController();
    String? pinError;
    String? askResult;
    final List<XFile> pickedFiles = [];
    final List<String> uploadedUrls = [];
    bool isUploading = false;
    bool isSubmitting = false;
    String? uploadError;
    XFile? failedPhoto; // kept after a dropped upload, so a retry needs no second photo

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          Future<void> upload(XFile file) async {
            setSheetState(() {
              isUploading = true;
              uploadError = null;
              failedPhoto = null;
              pickedFiles.add(file);
            });

            try {
              final url = await _repository.api.uploadFile(
                'job-proof',
                await WorkerPhotoService.bytesForUpload(file, kind: 'job-proof'),
                bookingId: task.id,
              );
              // Save it on the job, so the office sees it too
              await _repository.attachJobProof(task.id, fileUrl: url, proofType: 'AFTER_PHOTO');
              setSheetState(() {
                uploadedUrls.add(url);
                isUploading = false;
              });
            } catch (e) {
              setSheetState(() {
                pickedFiles.removeLast();
                isUploading = false;
                failedPhoto = file;
                uploadError = userMessage(e, fallbackKey: 'worker.kyc.upload_failed_please_retry');
              });
            }
          }

          Future<void> pickAndUpload(ImageSource source) async {
            if (pickedFiles.length >= 3) return;
            final picker = ImagePicker();
            final XFile? chosen;
            try {
              chosen = await picker.pickImage(
                source: source,
                imageQuality: 75,
                maxWidth: 1280,
                maxHeight: 1280,
              );
            } catch (_) {
              setSheetState(() => uploadError = tr('err_photo_unreadable'));
              return;
            }
            if (chosen == null) return;
            await upload(chosen);
          }

          void showSourcePicker() {
            showModalBottomSheet<void>(
              context: sheetCtx,
              builder: (_) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.camera_alt_rounded),
                      title: Text(tr('worker.common.take_photo')),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        pickAndUpload(ImageSource.camera);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.photo_library_rounded),
                      title: Text(tr('worker.common.choose_from_gallery')),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        pickAndUpload(ImageSource.gallery);
                      },
                    ),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(bottomCtx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('worker.task_details.complete_job_submit_proof'),
                        style: Theme.of(bottomCtx).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    // A way out for a worker who is not ready yet (no PIN); locked only while saving
                    IconButton(
                      key: const Key('completion_sheet_close'),
                      tooltip: tr('app.close'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: (isSubmitting || isUploading) ? null : () => Navigator.of(bottomCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  tr('worker.task_details.record_work_summary_and'),
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  decoration: InputDecoration(
                    labelText: tr('worker.task_details.work_resolution_notes'),
                    hintText: tr('worker.task_details.describe_parts_replaced_pressure'),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 14),

                // Photo thumbnails
                if (pickedFiles.isNotEmpty) ...[
                  SizedBox(
                    height: 80,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: pickedFiles.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: kIsWeb
                                ? Image.network(
                                    pickedFiles[i].path,
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                  )
                                : Image.file(
                                    File(pickedFiles[i].path),
                                    width: 80,
                                    height: 80,
                                    cacheWidth: (80 * MediaQuery.devicePixelRatioOf(context)).round(),
                                    fit: BoxFit.cover,
                                  ),
                          ),
                          // Overlay: uploading spinner or success tick
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: i < uploadedUrls.length
                                  ? Container(
                                      color: Colors.black26,
                                      child: const Icon(Icons.check_circle, color: Colors.white),
                                    )
                                  : Container(
                                      color: Colors.black38,
                                      child: const Center(
                                        child: SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                if (uploadError != null) ...[
                  Text(
                    uploadError!,
                    style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13),
                  ),
                  if (failedPhoto != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const Key('proof_retry'),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(tr('worker.common.retry')),
                        onPressed: isUploading ? null : () => upload(failedPhoto!),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],

                Row(
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                      label: Text(
                        pickedFiles.length >= 3
                            ? tr('worker.task_details.max_3_photos')
                            : tr('worker.task_details.add_photo_pickedfiles_3', {'pickedFiles': pickedFiles.length}),
                      ),
                      onPressed: (isUploading || pickedFiles.length >= 3)
                          ? null
                          : showSourcePicker,
                    ),
                    if (isUploading) ...[
                      const SizedBox(width: 12),
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 6),
                      Text(tr('worker.common.uploading'), style: TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                // Instead of the PIN: the customer confirms in their own app. Explicit, never on just opening (B-04)
                OutlinedButton.icon(
                  key: const Key('ask_customer_confirm'),
                  icon: const Icon(Icons.phone_android_rounded, size: 16),
                  label: Text(tr('worker.task_details.ask_customer_to_confirm')),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final yes = await showDialog<bool>(
                            context: sheetCtx,
                            builder: (dialogCtx) => AlertDialog(
                              content: Text(tr('worker.task_details.is_work_fully_finished')),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogCtx).pop(false),
                                  child: Text(tr('worker.common.cancel')),
                                ),
                                ElevatedButton(
                                  key: const Key('ask_customer_confirm_yes'),
                                  onPressed: () => Navigator.of(dialogCtx).pop(true),
                                  child: Text(tr('worker.task_details.yes_work_finished')),
                                ),
                              ],
                            ),
                          );
                          if (yes != true) return;
                          final sent = await _repository.markReadyForCompletion(task.id);
                          if (!sheetCtx.mounted) return;
                          // Inside the sheet: a snackbar would be hidden behind it
                          setSheetState(() => askResult = tr(sent
                              ? 'worker.task_details.customer_can_confirm_now'
                              : 'worker.task_details.could_not_ask_customer'));
                        },
                ),
                if (askResult != null) ...[
                  const SizedBox(height: 8),
                  Text(askResult!, key: const Key('ask_customer_result'), style: const TextStyle(fontSize: 13)),
                ],
                const SizedBox(height: 16),
                TextField(
                  key: const Key('completion_pin_field'),
                  controller: pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: tr('worker.task_details.customer_completion_pin'),
                    helperText: tr('worker.task_details.ask_the_customer_for_2'),
                    counterText: '',
                    errorText: pinError,
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: (isUploading || isSubmitting || uploadedUrls.isEmpty)
                      ? null
                      : () async {
                          final pin = pinController.text.trim();
                          if (pin.length != 4) {
                            setSheetState(() => pinError = tr('worker.task_details.enter_the_4_digit'));
                            return;
                          }
                          setSheetState(() {
                            isSubmitting = true;
                            pinError = null;
                          });
                          final notes = notesController.text.trim();
                          final success = await _repository.completeTask(
                            completionPin: pin,
                            taskId: task.id,
                            notes: notes.isNotEmpty
                                ? notes
                                : 'Job completed and verified by client.',
                            photoUrls: List<String>.from(uploadedUrls),
                          );
                          if (!bottomCtx.mounted) return;
                          if (!success) {
                            setSheetState(() {
                              isSubmitting = false;
                              pinError = _repository.lastActionError ?? tr('worker.task_details.not_accepted_check_the');
                            });
                            return;
                          }
                          Navigator.of(bottomCtx).pop();
                          if (success) {
                            NotificationRepository.instance.emitEvent(
                              JobCompletedEvent(
                                task.id,
                                task.title,
                                task.estimatedEarnings.toStringAsFixed(0),
                              ),
                            );
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  success
                                      ? tr('worker.task_details.task_tasknumber_marked_completed', {'taskNumber': task.taskNumber})
                                      : tr('worker.task_details.completion_failed_please_retry'),
                                ),
                                backgroundColor: success
                                    ? FixKaroDesignSystem.successGreen
                                    : FixKaroDesignSystem.errorRose,
                              ),
                            );
                          }
                          if (success) await _promptCashCollection(task);
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          uploadedUrls.isEmpty
                              ? tr('worker.task_details.add_at_least_1')
                              : tr('worker.task_details.confirm_completion_photos', {'count': uploadedUrls.length}),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSyncStatusBadge(String taskId) {
    return ValueListenableBuilder<List<WorkerQueuedAction>>(
      valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
      builder: (context, queue, _) {
        final state = WorkerOfflineSyncService.instance.getSyncStateForTask(taskId);
        switch (state) {
          case WorkerSyncState.pendingSync:
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.amber, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sync_rounded, size: 12, color: Colors.amber),
                  SizedBox(width: 4),
                  Text(tr('worker.task_details.pending_sync'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber)),
                ],
              ),
            );
          case WorkerSyncState.failed:
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: FixKaroDesignSystem.errorRose, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, size: 12, color: FixKaroDesignSystem.errorRose),
                  SizedBox(width: 4),
                  Text(tr('worker.task_details.sync_failed'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.errorRose)),
                ],
              ),
            );
          case WorkerSyncState.synced:
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_done_rounded, size: 12, color: FixKaroDesignSystem.successGreen),
                  SizedBox(width: 4),
                  Text(tr('worker.task_details.synced'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                ],
              ),
            );
        }
      },
    );
  }

  Widget _buildSyncFailureBanner(String taskId) {
    return ValueListenableBuilder<List<WorkerQueuedAction>>(
      valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
      builder: (context, queue, _) {
        final failure = WorkerOfflineSyncService.instance.getFailureMessageForTask(taskId);
        if (failure == null) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 16, color: FixKaroDesignSystem.errorRose),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('worker.task_details.sync_issue_failure', {'failure': failure}),
                  style: const TextStyle(fontSize: 11, color: FixKaroDesignSystem.errorRose),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Full-Screen Interactive Photo Viewer (Pinch-to-zoom & Swipe)
// ---------------------------------------------------------------------------
class _FullScreenPhotoViewer extends StatefulWidget {
  const _FullScreenPhotoViewer({
    required this.photoUrls,
    this.initialIndex = 0,
  });

  final List<String> photoUrls;
  final int initialIndex;

  @override
  State<_FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<_FullScreenPhotoViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          tr('worker.task_details.photo_currentindex_of_photourls', {'currentIndex': _currentIndex + 1, 'photoUrls': widget.photoUrls.length}),
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
      ),
      body: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.photoUrls.length,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemBuilder: (context, index) {
              final url = widget.photoUrls[index];
              return InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                        SizedBox(height: 12),
                        Text(tr('worker.task_details.failed_to_load_image'), style: TextStyle(color: Colors.white54)),
                      ],
                    ),
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                  ),
                ),
              );
            },
          ),
          if (widget.photoUrls.length > 1)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  widget.photoUrls.length,
                  (i) => Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _currentIndex == i ? Colors.white : Colors.white38,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
