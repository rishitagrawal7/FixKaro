import 'dart:math';

class WorkerEarningsOrderItem {
  final String orderId;
  final String serviceName;
  final DateTime date;
  final String paymentMethod;
  final double grossAmountRupees;
  final double commissionRupees;
  final double workerNetRupees;
  final String settlementStatus;
  final String orderStatus;

  const WorkerEarningsOrderItem({
    required this.orderId,
    required this.serviceName,
    required this.date,
    required this.paymentMethod,
    required this.grossAmountRupees,
    required this.commissionRupees,
    required this.workerNetRupees,
    required this.settlementStatus,
    required this.orderStatus,
  });

  bool get isCash =>
      paymentMethod.toUpperCase().contains('CASH') ||
      paymentMethod.toUpperCase().contains('POD') ||
      paymentMethod.toUpperCase().contains('COMPLETION');

  factory WorkerEarningsOrderItem.fromJson(Map<String, dynamic> json) {
    final rawDate = json['date'] ?? json['createdAt'] ?? json['completedAt'];
    DateTime parsedDate;
    if (rawDate is String) {
      parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    final gross = (json['grossAmountPaise'] != null)
        ? ((json['grossAmountPaise'] as num) / 100).toDouble()
        : ((json['amountPaise'] != null)
            ? ((json['amountPaise'] as num) / 100).toDouble()
            : ((json['grossRupees'] ?? json['amount'] ?? 0) as num).toDouble());

    final comm = (json['commissionPaise'] != null)
        ? ((json['commissionPaise'] as num) / 100).toDouble()
        : ((json['commissionRupees'] ?? (gross * 0.15)) as num).toDouble();

    final net = (json['workerNetPaise'] != null)
        ? ((json['workerNetPaise'] as num) / 100).toDouble()
        : ((json['netEarningPaise'] != null)
            ? ((json['netEarningPaise'] as num) / 100).toDouble()
            : ((json['workerNetRupees'] ?? (gross - comm)) as num).toDouble());

    return WorkerEarningsOrderItem(
      orderId: (json['orderId'] ?? json['bookingId'] ?? json['id'] ?? '-').toString(),
      serviceName: (json['serviceName'] ?? json['service'] ?? json['category'] ?? 'Home Service').toString(),
      date: parsedDate,
      paymentMethod: (json['paymentMethod'] ?? (json['isCash'] == true ? 'Cash on Completion' : 'Online UPI')).toString(),
      grossAmountRupees: double.parse(gross.toStringAsFixed(2)),
      commissionRupees: double.parse(comm.toStringAsFixed(2)),
      workerNetRupees: double.parse(net.toStringAsFixed(2)),
      settlementStatus: (json['settlementStatus'] ?? json['payoutStatus'] ?? 'SETTLED').toString(),
      orderStatus: (json['orderStatus'] ?? json['status'] ?? 'COMPLETED').toString(),
    );
  }
}

class WorkerMonthlyBreakdown {
  final String month;
  final int orders;
  final double grossRupees;
  final double commissionRupees;
  final double netRupees;
  final double paidRupees;
  final double pendingRupees;

  const WorkerMonthlyBreakdown({
    required this.month,
    required this.orders,
    required this.grossRupees,
    required this.commissionRupees,
    required this.netRupees,
    required this.paidRupees,
    required this.pendingRupees,
  });

  factory WorkerMonthlyBreakdown.fromJson(Map<String, dynamic> json) {
    return WorkerMonthlyBreakdown(
      month: (json['month'] ?? json['period'] ?? '-').toString(),
      orders: (json['orders'] as num?)?.toInt() ?? 0,
      grossRupees: ((json['grossRupees'] ?? ((json['grossPaise'] ?? 0) / 100)) as num).toDouble(),
      commissionRupees: ((json['commissionRupees'] ?? ((json['commissionPaise'] ?? 0) / 100)) as num).toDouble(),
      netRupees: ((json['netRupees'] ?? ((json['netPaise'] ?? 0) / 100)) as num).toDouble(),
      paidRupees: ((json['paidRupees'] ?? ((json['paidPaise'] ?? 0) / 100)) as num).toDouble(),
      pendingRupees: ((json['pendingRupees'] ?? ((json['pendingPaise'] ?? 0) / 100)) as num).toDouble(),
    );
  }
}

class WorkerEarningsReport {
  final String period;
  final DateTime? startDate;
  final DateTime? endDate;
  final int totalOrders;
  final int completedOrders;
  final int cancelledOrders;
  final double grossServiceValueRupees;
  final double platformCommissionRupees;
  final double cashCollectedRupees;
  final double onlineUpiEarningsRupees;
  final double netWorkerEarningsRupees;
  final double alreadySettledRupees;
  final double pendingSettlementRupees;
  final List<WorkerEarningsOrderItem> orders;
  final List<WorkerMonthlyBreakdown> monthlyBreakdown;

  const WorkerEarningsReport({
    required this.period,
    this.startDate,
    this.endDate,
    required this.totalOrders,
    required this.completedOrders,
    required this.cancelledOrders,
    required this.grossServiceValueRupees,
    required this.platformCommissionRupees,
    required this.cashCollectedRupees,
    required this.onlineUpiEarningsRupees,
    required this.netWorkerEarningsRupees,
    required this.alreadySettledRupees,
    required this.pendingSettlementRupees,
    required this.orders,
    required this.monthlyBreakdown,
  });

  factory WorkerEarningsReport.fromData(
    Map<String, dynamic> backendData, {
    String period = 'This Month',
    DateTime? startDate,
    DateTime? endDate,
    List<Map<String, dynamic>>? rawTransactions,
  }) {
    final rawOrdersList = (backendData['orders'] ??
            backendData['transactions'] ??
            backendData['items'] ??
            rawTransactions ??
            []) as List<dynamic>;

    final List<WorkerEarningsOrderItem> allOrders = rawOrdersList
        .whereType<Map<String, dynamic>>()
        .map((e) => WorkerEarningsOrderItem.fromJson(e))
        .toList();

    // Filter by date range if provided
    final filteredOrders = allOrders.where((item) {
      if (startDate != null && item.date.isBefore(startDate)) return false;
      if (endDate != null && item.date.isAfter(endDate.add(const Duration(days: 1)))) return false;
      return true;
    }).toList();

    int totalOrdersCount = filteredOrders.length;
    int completedCount = filteredOrders.where((o) => o.orderStatus.toUpperCase().contains('COMPLET')).length;
    int cancelledCount = filteredOrders.where((o) => o.orderStatus.toUpperCase().contains('CANCEL')).length;
    if (completedCount == 0 && totalOrdersCount > 0) {
      completedCount = totalOrdersCount - cancelledCount;
    }

    double gross = 0.0;
    double commission = 0.0;
    double net = 0.0;
    double cash = 0.0;
    double online = 0.0;

    for (final o in filteredOrders) {
      gross += o.grossAmountRupees;
      commission += o.commissionRupees;
      net += o.workerNetRupees;
      if (o.isCash) {
        cash += o.grossAmountRupees;
      } else {
        online += o.workerNetRupees;
      }
    }

    // Backend summary values if explicitly provided in envelope
    if (backendData.containsKey('grossEarningsPaise') && filteredOrders.isEmpty) {
      gross = ((backendData['grossEarningsPaise'] as num) / 100).toDouble();
      commission = ((backendData['commissionPaise'] as num? ?? 0) / 100).toDouble();
      net = ((backendData['netEarningsPaise'] as num? ?? 0) / 100).toDouble();
      cash = ((backendData['cashPaise'] as num? ?? 0) / 100).toDouble();
      online = ((backendData['upiPaise'] as num? ?? 0) / 100).toDouble();
      totalOrdersCount = (backendData['totalOrders'] as num?)?.toInt() ?? 0;
      completedCount = (backendData['completedOrders'] as num?)?.toInt() ?? totalOrdersCount;
    }

    final double settled = ((backendData['alreadySettledPaise'] ?? backendData['settledPaise'] ?? 0) as num) / 100;
    final double pending = ((backendData['pendingSettlementPaise'] ?? backendData['pendingPaise'] ?? 0) as num) / 100;

    final resolvedSettled = settled > 0 ? settled : max(0.0, net - pending);
    final resolvedPending = pending > 0 ? pending : max(0.0, net - resolvedSettled);

    // Monthly aggregation
    final Map<String, List<WorkerEarningsOrderItem>> monthlyGroups = {};
    for (final o in filteredOrders) {
      final key = '${_monthName(o.date.month)} ${o.date.year}';
      monthlyGroups.putIfAbsent(key, () => []).add(o);
    }

    final List<WorkerMonthlyBreakdown> monthlyList = [];
    monthlyGroups.forEach((m, list) {
      final mGross = list.fold(0.0, (s, i) => s + i.grossAmountRupees);
      final mComm = list.fold(0.0, (s, i) => s + i.commissionRupees);
      final mNet = list.fold(0.0, (s, i) => s + i.workerNetRupees);
      monthlyList.add(WorkerMonthlyBreakdown(
        month: m,
        orders: list.length,
        grossRupees: double.parse(mGross.toStringAsFixed(2)),
        commissionRupees: double.parse(mComm.toStringAsFixed(2)),
        netRupees: double.parse(mNet.toStringAsFixed(2)),
        paidRupees: double.parse(mNet.toStringAsFixed(2)),
        pendingRupees: 0.0,
      ));
    });

    return WorkerEarningsReport(
      period: period,
      startDate: startDate,
      endDate: endDate,
      totalOrders: totalOrdersCount,
      completedOrders: completedCount,
      cancelledOrders: cancelledCount,
      grossServiceValueRupees: double.parse(gross.toStringAsFixed(2)),
      platformCommissionRupees: double.parse(commission.toStringAsFixed(2)),
      cashCollectedRupees: double.parse(cash.toStringAsFixed(2)),
      onlineUpiEarningsRupees: double.parse(online.toStringAsFixed(2)),
      netWorkerEarningsRupees: double.parse(net.toStringAsFixed(2)),
      alreadySettledRupees: double.parse(resolvedSettled.toStringAsFixed(2)),
      pendingSettlementRupees: double.parse(resolvedPending.toStringAsFixed(2)),
      orders: filteredOrders,
      monthlyBreakdown: monthlyList,
    );
  }

  static String _monthName(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }
}
