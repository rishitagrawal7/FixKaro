import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import 'admin_shell.dart';

/// Server alerts on the admin Dashboard: GET /admin/alerts (unclaimed bookings, SOS, failed payments...),
/// pilot-health stop triggers and stuck payments. "Normal" is only said when every source answered, and
/// /admin/alerts also says that none of its own checks failed (`failedSources: []`).
class AdminOperationsAlertsPanel extends StatefulWidget {
  const AdminOperationsAlertsPanel({super.key, this.initialAlerts, this.refreshToken = 0, this.onNavigate});

  /// Rows given by the caller (tests, previews): nothing is fetched then.
  final List<Map<String, dynamic>>? initialAlerts;

  /// A new value reloads the alerts (the dashboard bumps it when it refreshes).
  final int refreshToken;
  final void Function(AdminNavSection)? onNavigate;

  @override
  State<AdminOperationsAlertsPanel> createState() => _AdminOperationsAlertsPanelState();
}

class _AdminOperationsAlertsPanelState extends State<AdminOperationsAlertsPanel> {
  List<Map<String, dynamic>> _alerts = [];

  /// Sources that could not be checked, as shown to the admin.
  List<String> _unchecked = [];
  bool _loading = false;
  int _request = 0;
  int _inFlight = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    if (widget.initialAlerts != null) {
      _alerts = _sorted(widget.initialAlerts!);
    } else {
      _load();
      // A new SOS must show without a click; a tick is skipped while a load is still running
      _poll = Timer.periodic(const Duration(seconds: 60), (_) {
        if (_inFlight == 0) _load(quiet: true);
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(AdminOperationsAlertsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialAlerts == null && oldWidget.refreshToken != widget.refreshToken) _load();
  }

  Future<Map> _get(String url) async {
    final res = await ApiClient().get(url);
    final data = res is Map && res['data'] is Map ? res['data'] : res;
    if (data is! Map) throw const FormatException('unexpected response');
    return data;
  }

  /// A [quiet] load (the timer) keeps what is on screen until the answers are in.
  Future<void> _load({bool quiet = false}) async {
    final request = ++_request;
    _inFlight++;
    if (!quiet) setState(() => _loading = true);
    final alerts = <Map<String, dynamic>>[];
    final unchecked = <String>[];

    Future<void> read(String name, Future<void> Function() body) async {
      try {
        await body();
      } on ApiException catch (e) {
        unchecked.add(switch (e.statusCode) {
          403 => '$name: your role cannot see this.',
          404 => '$name: not available on this server yet.',
          _ => '$name: could not be loaded.',
        });
      } catch (_) {
        unchecked.add('$name: could not be loaded.');
      }
    }

    await Future.wait([
      read('Server alerts', () async {
        final data = await _get(ApiConfig.adminAlerts);
        final rows = data['alerts'];
        // A row that cannot be read must not vanish into an empty, "Normal" list
        if (rows is! List || rows.any((r) => r is! Map)) throw const FormatException('alerts unreadable');
        // The route answers 200 even when one of its queries failed, so only an empty list clears it
        final failed = data['failedSources'];
        final named = failed is List && failed.isNotEmpty;
        if (failed is! List) {
          unchecked.add('Server alerts: not fully checked. This server does not say whether every check ran.');
        } else if (named) {
          unchecked.add('Some checks failed to load: ${failed.join(', ')}.');
        }
        alerts.addAll(rows
            .whereType<Map>()
            // Its own row says the same thing as the line above
            .where((a) => !(named && a['type'] == 'ALERT_SOURCE_FAILED'))
            .map((a) => _safe(Map<String, dynamic>.from(a))));
      }),
      read('Pilot health', () async {
        final health = await _get(ApiConfig.adminPilotHealth);
        // /admin/alerts lists partner SOS tickets only: a customer's SOS is counted here
        final openSos = ((health['info'] as Map?)?['support'] as Map?)?['openSos'];
        final triggers = health['triggers'];
        if (triggers is! List || triggers.any((t) => t is! Map) || openSos is! num) throw const FormatException('pilot health incomplete');
        if (openSos > 0) {
          alerts.add({
            'type': 'OPEN_SOS',
            'severity': 'CRITICAL',
            'title': 'Open SOS (customers and partners): ${openSos.toInt()}',
            'message': 'Someone asked for emergency help. Open the SOS screen now.',
          });
        }
        for (final t in triggers.whereType<Map>()) {
          if (t['breached'] != true) continue;
          final percent = t['unit'] == 'percent' ? '%' : '';
          alerts.add({
            'type': 'PILOT_HEALTH',
            'severity': 'CRITICAL',
            'title': 'Pilot stop trigger: ${t['label'] ?? t['key']}',
            'message': '${t['value']}$percent (limit ${t['threshold']}$percent, ${t['window']}). '
                'Follow the launch-day runbook.',
          });
        }
      }),
      read('Stuck payments', () async {
        final counts = (await _get(ApiConfig.adminMoneyHubOverview))['alerts'];
        final stuck = counts is Map ? counts['stuckPayments'] : null;
        if (stuck is! num) throw const FormatException('stuckPayments missing');
        if (stuck > 0) {
          alerts.add({
            'type': 'PAYMENT_STUCK',
            'severity': 'HIGH',
            'title': 'Stuck payments: ${stuck.toInt()}',
            'message': 'Not finished 15 minutes after they were started. Check them in Money Hub.',
          });
        }
      }),
    ]);

    _inFlight--;
    if (!mounted || request != _request) return;
    setState(() {
      _alerts = _sorted(alerts);
      _unchecked = unchecked..sort();
      _loading = false;
    });
  }

  /// A partner SOS ticket's subject and description hold free text, the worker id and GPS: the
  /// Dashboard, seen by every role, shows a fixed line only.
  static Map<String, dynamic> _safe(Map<String, dynamic> alert) => alert['type'] != 'WORKER_SOS'
      ? alert
      : {...alert, 'title': 'Partner SOS', 'message': 'A partner asked for emergency help. Open the SOS screen now.'};

  /// SOS first, then unclaimed bookings (someone is waiting), then the other critical rows.
  static List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> alerts) {
    int rank(Map<String, dynamic> a) => switch (a['type']) {
          'OPEN_SOS' || 'WORKER_SOS' => 0,
          'BOOKING_UNCLAIMED' => 1,
          _ => _isCritical(a) ? 2 : 3,
        };
    return [for (var r = 0; r < 4; r++) ...alerts.where((a) => rank(a) == r)];
  }

  static bool _isCritical(Map<String, dynamic> a) =>
      a['severity'] == 'CRITICAL' || a['type'] == 'PAYMENT_FAILED' || a['type'] == 'REFUND_FAILED';

  static AdminNavSection? _target(Object? type) => switch (type) {
        'LOW_RATING' => AdminNavSection.workers,
        'PAYMENT_FAILED' || 'REFUND_FAILED' || 'PAYMENT_STUCK' => AdminNavSection.payments,
        'KYC_OVERDUE' => AdminNavSection.kyc,
        'WORKER_SOS' || 'OPEN_SOS' => AdminNavSection.customerSafetySos,
        'PILOT_HEALTH' || 'ALERT_SOURCE_FAILED' => null,
        _ => AdminNavSection.bookings,
      };

  static IconData _icon(Object? type) => switch (type) {
        'BOOKING_UNCLAIMED' => Icons.person_search_rounded,
        'WORKER_SOS' || 'OPEN_SOS' => Icons.sos_rounded,
        'PILOT_HEALTH' => Icons.monitor_heart_outlined,
        'PAYMENT_STUCK' => Icons.hourglass_bottom_rounded,
        'LOW_RATING' => Icons.star_border_purple500_rounded,
        'PAYMENT_FAILED' => Icons.credit_card_off_rounded,
        'REFUND_FAILED' => Icons.money_off_rounded,
        'KYC_OVERDUE' => Icons.access_time_rounded,
        _ => Icons.timer_off_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final hasAlerts = _alerts.isNotEmpty;
    final checkedAll = !_loading && _unchecked.isEmpty;
    final tone = hasAlerts
        ? FixKaroDesignSystem.errorRose
        : (checkedAll ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber);
    final status = hasAlerts
        ? '${_alerts.length} Active'
        : (_loading ? 'Checking' : (checkedAll ? 'Normal' : 'Not checked'));

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminEditorialTheme.surface,
        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
        border: Border.all(
          color: hasAlerts ? FixKaroDesignSystem.errorRose.withValues(alpha: 0.35) : AdminEditorialTheme.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: tone, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Operations Alerts',
                  style: TextStyle(color: AdminEditorialTheme.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: tone.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                child: Text(status, style: TextStyle(color: tone, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(),
          if (!hasAlerts && checkedAll)
            const Text(
              'No open alerts reported by the server.',
              style: TextStyle(color: AdminEditorialTheme.textSecondary, fontSize: 13),
            ),
          for (final alert in _alerts) _row(alert),
          if (!_loading && _unchecked.isNotEmpty) ...[
            for (final line in _unchecked)
              Text(line, style: const TextStyle(color: FixKaroDesignSystem.warningAmber, fontSize: 13)),
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> alert) {
    final color = _isCritical(alert) ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.warningAmber;
    final target = _target(alert['type']);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: target == null ? null : () => widget.onNavigate?.call(target),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_icon(alert['type']), color: color, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alert['title']?.toString() ?? 'Alert',
                    style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    alert['message']?.toString() ?? '',
                    style: const TextStyle(color: AdminEditorialTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
