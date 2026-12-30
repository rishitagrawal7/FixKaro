/// Tells the customer about the late-cancellation fee before they book, when it is charged on
/// pay-after-service bookings. Shows nothing while that is switched off.
library;

import 'package:flutter/material.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';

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
        final data = snapshot.data;
        if (data is! Map) return const SizedBox.shrink();
        if (data['enabled'] != true) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('late_fee.none'), style: Theme.of(context).textTheme.bodySmall),
                Text(tr('bookings_list.reschedule_rule'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          );
        }
        final due = ((data['duePaise'] as num?) ?? 0) / 100;
        final feePaise = data['feePaise'];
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
              if (feePaise is num)
                Text(tr('late_fee.policy', {'amount': (feePaise / 100).toStringAsFixed(0)}), style: style),
              Text(tr('bookings_list.reschedule_rule'), style: style),
            ],
          ),
        );
      },
    );
  }
}
