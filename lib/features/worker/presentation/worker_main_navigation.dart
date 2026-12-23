import 'package:flutter/material.dart';

import 'worker_pending_sync_banner.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_logo.dart';
import '../data/worker_repository.dart';
import '../services/worker_connectivity_service.dart';
import '../services/worker_location_service.dart';
import '../services/worker_job_poller.dart';
import '../services/worker_offline_sync_service.dart';
import 'worker_task_details_screen.dart';
import 'widgets/worker_permission_dialog.dart';
import 'worker_activity_view.dart';
import 'worker_dashboard_view.dart';
import 'worker_earnings_view.dart';
import 'worker_login_screen.dart';
import 'worker_notifications_view.dart';
import 'worker_profile_view.dart';
import 'worker_tasks_view.dart';

class WorkerMainNavigation extends StatefulWidget {
  const WorkerMainNavigation({super.key});

  @override
  State<WorkerMainNavigation> createState() => _WorkerMainNavigationState();
}

class _WorkerMainNavigationState extends State<WorkerMainNavigation> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isSosSubmitting = false;

  /// PJ-01 / PJ-03: new offers, cancels, moves and reschedules reach the worker without push
  late final WorkerJobPoller _poller = WorkerJobPoller(
    readTasks: () => _repository.tasksNotifier.value,
    refresh: _repository.refreshTasksFromBackend,
    shouldPoll: () => _repository.isLoggedInNotifier.value && _repository.profileNotifier.value.isOnline,
    onChanges: _showJobChanges,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repository.isLoggedInNotifier.addListener(_onSessionChanged);
    if (_repository.isLoggedInNotifier.value) {
      _repository.refreshProfileFromBackend();
      _repository.refreshTasksFromBackend();
    }
    _poller.start();
  }

  @override
  void dispose() {
    _poller.stop();
    WidgetsBinding.instance.removeObserver(this);
    _repository.isLoggedInNotifier.removeListener(_onSessionChanged);
    super.dispose();
  }

  /// Poll only while the app is in front; look at once when it comes back
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _poller.start();
      _poller.tick();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _poller.stop();
    }
  }

  void _showJobChanges(List<WorkerJobChange> changes) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    for (final c in changes) {
      final ref = c.task.taskNumber.isNotEmpty ? c.task.taskNumber : c.task.title;
      final text = switch (c.kind) {
        WorkerJobChangeKind.newOffer => FixKaroLocalization.tr('worker.poll.new_job', {'ref': ref}),
        WorkerJobChangeKind.removed => FixKaroLocalization.tr('worker.poll.job_removed', {'ref': ref}),
        WorkerJobChangeKind.rescheduled => FixKaroLocalization.tr('worker.poll.job_rescheduled', {'ref': ref}),
      };
      messenger.showSnackBar(SnackBar(
        key: Key('worker_poll_${c.kind.name}'),
        content: Text(text),
        duration: const Duration(seconds: 6),
        behavior: SnackBarBehavior.floating,
        action: c.kind == WorkerJobChangeKind.removed
            ? null
            : SnackBarAction(
                label: FixKaroLocalization.tr('worker.fcm_service.view'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => WorkerTaskDetailsScreen(taskId: c.task.id)),
                ),
              ),
      ));
    }
  }

  /// Signed out or the session expired: back to sign-in
  void _onSessionChanged() {
    if (_repository.isLoggedInNotifier.value || !mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WorkerLoginScreen()),
      (_) => false,
    );
  }

  void _onTabSelected(int index) {
    setState(() => _currentIndex = index);
    if (index == 0 || index == 1) {
      _repository.refreshTasksFromBackend();
    }
  }

  // Signing out flips isLoggedInNotifier, and _onSessionChanged opens sign-in
  Future<void> _handleLogout() => _repository.logout();

  void _showSosDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: FixKaroDesignSystem.cardSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: FixKaroDesignSystem.errorRose,
                  size: 44,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                FixKaroLocalization.tr('worker_sos_confirm'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 8),
              Text(
                FixKaroLocalization.tr('worker_sos_desc'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.errorRose,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: _isSosSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.emergency_rounded, size: 20),
                  label: Text(
                    _isSosSubmitting ? tr('worker.main_navigation.sending_alert') : tr('worker.main_navigation.trigger_emergency_sos'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: _isSosSubmitting
                      ? null
                      : () async {
                          setSheetState(() => _isSosSubmitting = true);
                          final activeJobId = WorkerLocationService.instance.activeTrackingJobId;

                          final res = await _repository.triggerSos(
                            bookingId: activeJobId,
                            latitude: null, // GPS gathered automatically or via platform
                            longitude: null,
                            reason: 'Emergency trigger from Worker App',
                          );

                          if (sheetCtx.mounted) {
                            Navigator.of(sheetCtx).pop();
                          }
                          setSheetState(() => _isSosSubmitting = false);

                          if (context.mounted) {
                            if (res != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(tr('worker.main_navigation.emergency_alert_sent_operations')),
                                  backgroundColor: FixKaroDesignSystem.errorRose,
                                  duration: Duration(seconds: 6),
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(tr('worker.main_navigation.failed_to_transmit_sos')),
                                  backgroundColor: FixKaroDesignSystem.errorRose,
                                ),
                              );
                            }
                          }
                        },
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(sheetCtx).pop(),
                child: Text(FixKaroLocalization.tr('worker_sos_cancel')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showResolveSosDialog(BuildContext context, String incidentId) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(FixKaroLocalization.tr('worker_sos_resolve')),
        content: Text(FixKaroLocalization.tr('worker_sos_resolve_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(FixKaroLocalization.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final success = await _repository.resolveSos(incidentId);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(success ? tr('worker.main_navigation.sos_emergency_marked_resolved') : tr('worker.main_navigation.failed_to_resolve_sos')),
                    backgroundColor: success ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                  ),
                );
              }
            },
            child: Text(tr('worker.main_navigation.confirm_safe')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, currentLang, _) {
        final l10n = AppLocalizations.of(context);
        final tabs = [
          (label: l10n?.homeTab ?? FixKaroLocalization.tr('worker_home'), title: l10n?.homeTab ?? FixKaroLocalization.tr('worker_home')),
          (label: l10n?.jobsTab ?? FixKaroLocalization.tr('worker_jobs'), title: l10n?.jobsTab ?? FixKaroLocalization.tr('worker_my_jobs')),
          (label: l10n?.earningsTab ?? 'Earnings', title: l10n?.earningsTab ?? 'Earnings & Payouts'),
          (label: l10n?.activityTab ?? 'Activity', title: l10n?.activityTab ?? 'Partner Activity'),
          (label: l10n?.profileTab ?? FixKaroLocalization.tr('worker_profile'), title: l10n?.profileTab ?? FixKaroLocalization.tr('worker_my_profile')),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const FixKaroLogo.symbol(height: 22, width: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tabs[_currentIndex].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              // SOS Emergency One-Tap Button
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ValueListenableBuilder<Map<String, dynamic>?>(
                  valueListenable: _repository.activeSosNotifier,
                  builder: (context, activeSos, _) {
                    final isSosActive = activeSos != null;
                    return IconButton(
                      tooltip: isSosActive ? tr('worker.main_navigation.sos_active_tap_to') : tr('worker.task_details.emergency_sos_alert'),
                      icon: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: isSosActive
                              ? FixKaroDesignSystem.errorRose
                              : FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.emergency_rounded,
                          color: isSosActive ? Colors.white : FixKaroDesignSystem.errorRose,
                          size: 20,
                        ),
                      ),
                      onPressed: () {
                        if (isSosActive) {
                          _showResolveSosDialog(context, activeSos['incidentId'] ?? activeSos['id']);
                        } else {
                          _showSosDialog(context);
                        }
                      },
                    );
                  },
                ),
              ),
              if (_currentIndex == 0)
                ValueListenableBuilder(
                  valueListenable: _repository.profileNotifier,
                  builder: (_, profile, _) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: profile.isOnline
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroTheme.mutedText,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          profile.isOnline
                              ? FixKaroLocalization.tr('worker_online')
                              : FixKaroLocalization.tr('worker_offline'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: profile.isOnline
                                ? FixKaroDesignSystem.successGreen
                                : FixKaroTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ValueListenableBuilder(
                valueListenable: _repository.notificationsNotifier,
                builder: (context, notifs, _) {
                  final unreadCount = notifs.where((n) => !n.isRead).length;
                  return IconButton(
                    tooltip: tr('worker.main_navigation.partner_alerts'),
                    icon: Badge(
                      isLabelVisible: unreadCount > 0,
                      label: Text(
                        unreadCount > 99 ? '99+' : '$unreadCount',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: FixKaroDesignSystem.errorRose,
                      child: const Icon(Icons.notifications_outlined, size: 22),
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(tr('worker.main_navigation.partner_alerts'))),
                            body: const WorkerNotificationsView(),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              const SizedBox(width: 4),
            ],
          ),

      body: Column(
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: WorkerConnectivityService.instance.isOnlineNotifier,
            builder: (context, isOnline, _) {
              if (isOnline) return const SizedBox.shrink();
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                color: FixKaroDesignSystem.errorRose,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      l10n?.noInternet ?? 'No Internet Connection. Reconnecting...',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          // Actions saved offline and still waiting to reach the server (or refused by it), with Retry
          const WorkerPendingSyncBanner(),
          ValueListenableBuilder<WorkerGpsTelemetry>(
            valueListenable: WorkerLocationService.instance.telemetryNotifier,
            builder: (context, telemetry, _) {
              final needsPrompt = telemetry.activeJobId != null &&
                  (telemetry.status == WorkerGpsStatus.gpsDisabled ||
                      telemetry.status == WorkerGpsStatus.permissionDenied ||
                      telemetry.status == WorkerGpsStatus.permissionDeniedForever);
              if (!needsPrompt) return const SizedBox.shrink();
              final kind = telemetry.status == WorkerGpsStatus.gpsDisabled
                  ? WorkerPermissionKind.gpsDisabled
                  : telemetry.status == WorkerGpsStatus.permissionDeniedForever
                      ? WorkerPermissionKind.locationDeniedForever
                      : WorkerPermissionKind.locationDenied;
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                color: FixKaroDesignSystem.warningAmber,
                child: Row(
                  children: [
                    const Icon(Icons.location_off_rounded, color: Colors.black87, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('worker.main_navigation.statusdisplay_gps_needed_for', {'statusDisplay': telemetry.statusDisplay}),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => WorkerPermissionDialog(kind: kind),
                        );
                      },
                      child: Text(tr('worker.main_navigation.fix')),
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: [
                WorkerDashboardView(onNavigateToTab: _onTabSelected),
                const WorkerTasksView(),
                const WorkerEarningsView(),
                const WorkerActivityView(),
                WorkerProfileView(onLogout: _handleLogout),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabSelected,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: l10n?.homeTab ?? FixKaroLocalization.tr('worker_home'),
          ),
          NavigationDestination(
            icon: ValueListenableBuilder<List<WorkerQueuedAction>>(
              valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
              builder: (_, queue, _) {
                final pending = queue.where((a) => a.syncStatus == WorkerSyncState.pendingSync).length;
                return Badge(
                  isLabelVisible: pending > 0,
                  label: Text(tr('worker.main_navigation.pending', {'pending': pending})),
                  child: const Icon(Icons.work_outline_rounded),
                );
              },
            ),
            selectedIcon: ValueListenableBuilder<List<WorkerQueuedAction>>(
              valueListenable: WorkerOfflineSyncService.instance.queueNotifier,
              builder: (_, queue, _) {
                final pending = queue.where((a) => a.syncStatus == WorkerSyncState.pendingSync).length;
                return Badge(
                  isLabelVisible: pending > 0,
                  label: Text(tr('worker.main_navigation.pending', {'pending': pending})),
                  child: const Icon(Icons.work_rounded),
                );
              },
            ),
            label: l10n?.jobsTab ?? FixKaroLocalization.tr('worker_jobs'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
            label: l10n?.earningsTab ?? 'Earnings',
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
            label: l10n?.activityTab ?? 'Activity',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: l10n?.profileTab ?? FixKaroLocalization.tr('worker_profile'),
          ),
        ],
      ),
    );
      },
    );
  }
}
