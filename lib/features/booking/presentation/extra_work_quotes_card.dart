import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';

import '../../../core/network/user_message.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';
import 'pay_online.dart';
import '../../../core/services/localization_service.dart';
import '../data/cash_payment_recorder.dart';

/// Lets the customer approve or reject extra work, and pay any balance it leaves.
/// Shows nothing when there is no extra work. Reloads whenever [refresh] fires.
class ExtraWorkQuotesCard extends StatefulWidget {
  const ExtraWorkQuotesCard({super.key, required this.booking, this.refresh, this.apiClient});

  final BookingModel booking;
  final Listenable? refresh;
  final ApiClient? apiClient;

  @override
  State<ExtraWorkQuotesCard> createState() => _ExtraWorkQuotesCardState();
}

class _ExtraWorkQuotesCardState extends State<ExtraWorkQuotesCard> {
  late final ApiClient _api = widget.apiClient ?? ApiClient();
  List<Map<String, dynamic>> _quotes = const [];
  int _amountDuePaise = 0;
  bool _isBusy = false;

  static const _pendingStatuses = {'PENDING', 'PENDING_CUSTOMER_APPROVAL'};

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(ExtraWorkQuotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh?.removeListener(_load);
      widget.refresh?.addListener(_load);
    }
    if (oldWidget.booking.id != widget.booking.id) {
      _quotes = const [];
      _amountDuePaise = 0;
      _load();
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final bookingId = widget.booking.id;
    try {
      final res = await _api.get('${ApiConfig.bookingById(bookingId)}/extra-work-quotes');
      final list = res is Map ? res['data'] : res;
      final quotes = <Map<String, dynamic>>[
        if (list is List)
          for (final q in list)
            if (q is Map) Map<String, dynamic>.from(q),
      ];
      var due = 0;
      if (quotes.any((q) => q['status'] == 'APPROVED' || q['status'] == 'EXECUTED')) {
        final booking = await _api.get(ApiConfig.bookingById(bookingId));
        final data = booking is Map && booking['data'] is Map ? booking['data'] : booking;
        if (data is Map) due = (data['amountDuePaise'] as num?)?.toInt() ?? 0;
      }
      if (!mounted || bookingId != widget.booking.id) return;
      setState(() {
        _quotes = quotes;
        _amountDuePaise = due;
      });
    } catch (e) {
      // Keep what is on screen; the next refresh tries again
      debugPrint('ExtraWorkQuotesCard: load failed: $e');
    }
  }

  Future<void> _respond(String quoteId, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isBusy = true);
    try {
      await _api.post(
        '${ApiConfig.bookingById(widget.booking.id)}/extra-work-quotes/$quoteId/respond',
        body: {'action': action},
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(userMessage(e, fallbackKey: 'extra_work_quotes.could_not_send_your_answer'))),
      );
    }
    await _load();
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _payBalance() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await payOnlineForBooking(context, widget.booking, amount: _amountDuePaise / 100);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(userMessage(e))));
      }
    } finally {
      // The button never stays disabled after a failed payment attempt
      if (mounted) setState(() => _isBusy = false);
    }
  }

  static String _rupees(Object? paise) {
    final value = ((paise as num?) ?? 0) / 100;
    return '₹${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2)}';
  }

  @override
  Widget build(BuildContext context) {
    final shown = _quotes.where((q) => q['status'] != 'REJECTED').toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: FixKaroDesignSystem.spacingLg),
      child: FixKaroSectionCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('extra_work_quotes.extra_work'), style: theme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            for (final quote in shown) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text(tr('extra_work_quotes.fmt_quote', {'quote': quote['title'] ?? tr('extra_work_quotes.extra_work')}), style: theme.bodyMedium)),
                  const SizedBox(width: 8),
                  Text(
                    _rupees(quote['totalAmountPaise']),
                    style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              if ('${quote['description'] ?? ''}'.isNotEmpty)
                Text(tr('extra_work_quotes.fmt_quote', {'quote': quote['description']}), style: theme.bodySmall),
              const SizedBox(height: 8),
              if (_pendingStatuses.contains(quote['status']))
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isBusy ? null : () => _respond('${quote['id']}', 'APPROVE'),
                        child: Text(tr('extra_work_quotes.approve')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isBusy ? null : () => _respond('${quote['id']}', 'REJECT'),
                        child: Text(tr('extra_work_quotes.reject')),
                      ),
                    ),
                  ],
                )
              else
                Text(
                  tr('extra_work_quotes.approved'),
                  style: theme.bodySmall?.copyWith(color: FixKaroDesignSystem.successGreen),
                ),
            ],
            // Not after "I paid in cash": the balance is settled with the professional then
            if (_amountDuePaise > 0 && !CashPaymentRecorder.blocksOnlinePayment(widget.booking.id)) ...[
              const Divider(height: 24),
              Text(
                tr(FeatureFlagService.instance.offerOnlinePayment
                    ? 'extra_work_quotes.balance_due_pay_online_or'
                    : 'extra_work_quotes.balance_due_cash', {'_amountDuePaise': _rupees(_amountDuePaise)}),
                style: theme.bodySmall,
              ),
              const SizedBox(height: 8),
              if (FeatureFlagService.instance.offerOnlinePayment) SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isBusy ? null : _payBalance,
                  child: Text(tr('extra_work_quotes.pay_online', {'_amountDuePaise': _rupees(_amountDuePaise)})),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
