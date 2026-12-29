import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../services/worker_reliability_service.dart';

/// How to stop the phone from delaying job alerts. Always skippable.
class WorkerReliabilityScreen extends StatefulWidget {
  const WorkerReliabilityScreen({super.key});

  @override
  State<WorkerReliabilityScreen> createState() => _WorkerReliabilityScreenState();
}

class _WorkerReliabilityScreenState extends State<WorkerReliabilityScreen> with WidgetsBindingObserver {
  final _service = WorkerReliabilityService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Look again when the worker comes back from the phone's settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _service.refresh();
  }

  WorkerSettingsResult? _feedback;

  Future<void> _open(WorkerSettingsPage page) async {
    final result = await _service.open(page);
    if (!mounted) return;
    setState(() {
      _feedback = result == WorkerSettingsResult.page ||
              (result == WorkerSettingsResult.appSettings && page == WorkerSettingsPage.app)
          ? null
          : result;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('worker.reliability.title'), maxLines: 2)),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_feedback != null)
              Semantics(
                liveRegion: true,
                child: Text(tr(_feedback == WorkerSettingsResult.failed
                    ? 'worker.reliability.open_failed'
                    : 'worker.reliability.opened_app_settings')),
              ),
            TextButton(
              key: const Key('worker_reliability_app_settings'),
              onPressed: () => _open(WorkerSettingsPage.app),
              child: Text(tr('worker.reliability.open_app_settings'), textAlign: TextAlign.center),
            ),
            ElevatedButton(
              key: const Key('worker_reliability_done'),
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(tr('worker.reliability.done'), textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<WorkerReliabilityStatus?>(
          valueListenable: _service.statusNotifier,
          builder: (context, status, _) {
            final family = status?.family ?? WorkerPhoneFamily.other;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(tr('worker.reliability.intro'), style: const TextStyle(fontSize: 15)),
                const SizedBox(height: 8),
                Text(tr('worker.reliability.reopen'), style: const TextStyle(fontSize: 15)),
                const SizedBox(height: 16),
                _section(
                  key: 'battery',
                  title: tr('worker.reliability.battery_title'),
                  body: tr('worker.reliability.battery_body'),
                  warning: (status?.batteryOptimised ?? false) || (status?.backgroundRestricted ?? false),
                  page: WorkerSettingsPage.battery,
                  button: tr('worker.reliability.open_battery'),
                ),
                if (family != WorkerPhoneFamily.other)
                  _section(
                    key: 'autostart',
                    title: tr('worker.reliability.autostart_title'),
                    body: tr('worker.reliability.steps_${family.name}'),
                    page: WorkerSettingsPage.autostart,
                    button: tr('worker.reliability.open_autostart'),
                  ),
                _section(
                  key: 'notifications',
                  title: tr('worker.reliability.notifications_title'),
                  body: tr('worker.reliability.notifications_body'),
                  warning: status?.notificationsOff ?? false,
                  page: WorkerSettingsPage.notifications,
                  button: tr('worker.reliability.open_notifications'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section({
    required String key,
    required String title,
    required String body,
    required WorkerSettingsPage page,
    required String button,
    bool warning = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(fontSize: 13)),
            if (warning) ...[
              const SizedBox(height: 6),
              Text(
                tr('worker.reliability.needs_fix'),
                key: Key('worker_reliability_warning_$key'),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: FixKaroDesignSystem.errorRose),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton(
              key: Key('worker_reliability_open_$key'),
              onPressed: () => _open(page),
              child: Text(button, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
