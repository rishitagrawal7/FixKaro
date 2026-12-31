/// The cancellation rule shown before booking. The fee amount appears only when the server says
/// it is charged on pay-after-service bookings.
library;

import 'package:flutter/material.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';

Future<dynamic> _fetchLateFee() async {
  try {
    return await ApiClient().get('${ApiConfig.baseUrl}/api/v1/customer/late-fee');
  } catch (_) {
    return null;
  }
}

/// The cancel dialog's charge line. Asks the server only when the answer depends on its switch.
class CancellationNoticeText extends StatefulWidget {
  const CancellationNoticeText({super.key, required this.booking, this.style, this.sentence, this.load = _fetchLateFee});

  final BookingModel booking;
  final TextStyle? style;

  /// Puts the notice inside a longer sentence.
  final String Function(String notice)? sentence;

  /// Replaced in tests.
  final Future<dynamic> Function() load;

  @override
  State<CancellationNoticeText> createState() => _CancellationNoticeTextState();
}

class _CancellationNoticeTextState extends State<CancellationNoticeText> {
  late final Future<dynamic>? _fee = widget.booking.cancelFeeNeedsServer ? widget.load() : null;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _fee,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final notice = widget.booking.cancellationNoticeFor(
            cashFeeCharged: data is Map && data['enabled'] is bool ? data['enabled'] as bool : null);
        return Text(widget.sentence?.call(notice) ?? notice, style: widget.style);
      },
    );
  }
}

class LateFeeNotice extends StatefulWidget {
  const LateFeeNotice({super.key, this.load});

  /// Replaced in tests.
  final Future<dynamic> Function()? load;

  @override
  State<LateFeeNotice> createState() => _LateFeeNoticeState();
}

class _LateFeeNoticeState extends State<LateFeeNotice> {
  late final Future<dynamic> _fee = _load();

  Future<dynamic> _load() async {
    try {
      return await (widget.load ?? () => ApiClient().get('${ApiConfig.baseUrl}/api/v1/customer/late-fee'))();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _fee,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const SizedBox.shrink();
        final data = snapshot.data is Map ? snapshot.data as Map : const {};
        final charged = data['enabled'] == true;
        final due = charged ? ((data['duePaise'] as num?) ?? 0) / 100 : 0;
        final fee = charged ? ((data['feePaise'] as num?) ?? 0) / 100 : 0;
        final style = Theme.of(context).textTheme.bodySmall;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (due > 0)
                Text(
                  tr('late_fee.due', {'amount': due.toStringAsFixed(0)}),
                  style: style?.copyWith(fontWeight: FontWeight.bold),
                ),
              Text(tr('cancel_rule.free'), style: style),
              // Charged but no amount sent: say nothing about that stage, never "free"
              if (!charged || data['feePaise'] is num)
                Text(
                  fee > 0 ? tr('late_fee.policy', {'amount': fee.toStringAsFixed(0)}) : tr('cancel_rule.on_the_way'),
                  style: style,
                ),
              Text(tr('cancel_rule.arrived'), style: style),
              Text(tr('bookings_list.reschedule_rule'), style: style),
            ],
          ),
        );
      },
    );
  }
}
