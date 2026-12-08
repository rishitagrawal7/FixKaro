import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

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
          content: Text('$channel attempt recorded ($_contactAttemptsCount/2 required).'),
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
            content: Text(res['message'] ?? 'No-show resolved. ₹150 credited.'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isResolving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not accepted. Mark your arrival, wait 10 minutes and try the customer twice, then retry.'),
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
        title: Text('Customer No-Show (#${widget.taskNumber})'),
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
                              ? 'WAITING PERIOD COMPLETE'
                              : '${(_remainingWaitSeconds ~/ 60).toString().padLeft(2, '0')}:${(_remainingWaitSeconds % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: _remainingWaitSeconds == 0 ? FixKaroDesignSystem.successGreen : FixKaroTheme.carbonBlack,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Mandatory 10-Minute Doorstep Waiting Window',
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
                            const Text('Mandatory Contact Attempts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (_contactAttemptsCount >= 2 ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$_contactAttemptsCount/2 Logged',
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
                        Text('Customer: ${widget.customerName}', style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _logContactAttempt('CALL'),
                                icon: const Icon(Icons.phone_in_talk_rounded, size: 16),
                                label: const Text('Log Phone Call'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _logContactAttempt('CHAT'),
                                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                                label: const Text('Log Chat Message'),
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
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.monetization_on_outlined, color: FixKaroDesignSystem.successGreen, size: 24),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('₹150 Guaranteed Visit Fee Compensation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              SizedBox(height: 4),
                              Text(
                                'If the customer does not open the door after the 10-minute timer and 2 verified contact attempts, the booking is cancelled and ₹150 is credited immediately to your ledger to cover fuel & transit time.',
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
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen),
                          SizedBox(width: 8),
                          Text('No-Show Resolved. ₹150 Credited to Ledger.', style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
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
                            ? 'Processing...'
                            : (canResolve ? 'Submit No-Show & Claim ₹150' : 'Waiting for Timer & 2 Attempts'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
