import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerCustomerNoShowScreen extends StatefulWidget {
  const WorkerCustomerNoShowScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
    required this.customerName,
  });

  final String jobId;
  final String taskNumber;
  final String customerName;

  @override
  State<WorkerCustomerNoShowScreen> createState() => _WorkerCustomerNoShowScreenState();
}

class _WorkerCustomerNoShowScreenState extends State<WorkerCustomerNoShowScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  bool _isResolving = false;
  Timer? _countdownTimer;

  int _remainingWaitSeconds = 600; // 10 minutes
  int _contactAttemptsCount = 0;
  bool _isResolved = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() => _isLoading = true);
    try {
      final s = await _repository.fetchNoShowStatus(widget.jobId);
      if (mounted) {
        final elapsed = s['elapsedWaitSeconds'] as int? ?? 0;
        final minWait = s['minWaitSeconds'] as int? ?? 600;
        setState(() {
          _remainingWaitSeconds = (minWait - elapsed).clamp(0, minWait);
          _contactAttemptsCount = s['contactAttemptsCount'] as int? ?? 0;
          _isResolved = s['isResolved'] == true;
          _isLoading = false;
        });

        if (_remainingWaitSeconds > 0) {
          _countdownTimer?.cancel();
          _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted && _remainingWaitSeconds > 0) {
              setState(() => _remainingWaitSeconds--);
            }
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _logContactAttempt(String channel) async {
    final ok = await _repository.recordNoShowContactAttempt(
      widget.jobId,
      channel,
      note: 'Attempted $channel contact with customer at doorstep',
    );
    if (ok && mounted) {
      setState(() => _contactAttemptsCount++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.customer_no_show.channel_attempt_recorded_contactattemptscount', {'channel': channel, 'contactAttemptsCount': _contactAttemptsCount})),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
    }
  }

  Future<void> _handleResolveNoShow() async {
    setState(() => _isResolving = true);
    try {
      final res = await _repository.resolveCustomerNoShow(widget.jobId);
      if (mounted) {
        setState(() {
          _isResolved = true;
          _isResolving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? tr('worker.no_show.recorded')),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isResolving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.customer_no_show.not_accepted_mark_your')),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResolve = _remainingWaitSeconds == 0 && _contactAttemptsCount >= 2 && !_isResolved;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.customer_no_show.customer_no_show_tasknumber', {'taskNumber': widget.taskNumber})),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Waiting Timer Card
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.cardSurface,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.timer_outlined, size: 40, color: FixKaroDesignSystem.warningAmber),
                        const SizedBox(height: 12),
                        Text(
                          _remainingWaitSeconds == 0
                              ? tr('worker.customer_no_show.waiting_period_complete')
                              : '${(_remainingWaitSeconds ~/ 60).toString().padLeft(2, '0')}:${(_remainingWaitSeconds % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: _remainingWaitSeconds == 0 ? FixKaroDesignSystem.successGreen : FixKaroTheme.carbonBlack,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('worker.customer_no_show.mandatory_10_minute_doorstep'),
                          style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Contact Attempts Verification Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(tr('worker.customer_no_show.mandatory_contact_attempts'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (_contactAttemptsCount >= 2 ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                tr('worker.customer_no_show.contactattemptscount_2_logged', {'contactAttemptsCount': _contactAttemptsCount}),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _contactAttemptsCount >= 2 ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(tr('worker.customer_no_show.customer_customername', {'customerName': widget.customerName}), style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _logContactAttempt('CALL'),
                                icon: const Icon(Icons.phone_in_talk_rounded, size: 16),
                                label: Text(tr('worker.customer_no_show.log_phone_call')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _logContactAttempt('CHAT'),
                                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                                label: Text(tr('worker.customer_no_show.log_chat_message')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Visiting Compensation Notice
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.softSand,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.monetization_on_outlined, color: FixKaroDesignSystem.successGreen, size: 24),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('worker.customer_no_show.150_guaranteed_visit_fee'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              SizedBox(height: 4),
                              Text(
                                tr('worker.customer_no_show.if_the_customer_does'),
                                style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (_isResolved)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(tr('worker.customer_no_show.no_show_resolved_150'), style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: canResolve ? FixKaroDesignSystem.errorRose : Colors.grey,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: canResolve && !_isResolving ? _handleResolveNoShow : null,
                      icon: _isResolving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.person_off_rounded),
                      label: Text(
                        _isResolving
                            ? tr('worker.no_show.processing')
                            : (canResolve ? tr('worker.customer_no_show.submit_no_show_claim') : tr('worker.customer_no_show.waiting_for_timer_2')),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
