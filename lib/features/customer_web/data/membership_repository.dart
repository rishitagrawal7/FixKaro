import '../../../../core/services/app_config_service.dart';
import 'package:flutter/foundation.dart';

class AmcPlan {
  const AmcPlan({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.durationMonths,
    required this.discountPercentage,
    required this.freeServicesCount,
  });

  final String id;
  final String name;
  final String description;
  final double price;
  final int durationMonths;
  final int discountPercentage;
  final int freeServicesCount;
}

class UserMembership {
  const UserMembership({
    required this.id,
    required this.planId,
    required this.planName,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.freeServicesRemaining,
    required this.discountPercentage,
  });

  final String id;
  final String planId;
  final String planName;
  final DateTime startDate;
  final DateTime endDate;
  final String status;
  final int freeServicesRemaining;
  final int discountPercentage;
}

class MembershipRepository {
  MembershipRepository._internal();

  static final MembershipRepository instance = MembershipRepository._internal();

  List<AmcPlan> get availablePlans {
    final raw = AppConfigService.instance.amcPlans;
    return raw.map((p) => AmcPlan(
      id: p['id']?.toString() ?? 'plan_amc',
      name: p['name']?.toString() ?? 'FixKaro AMC',
      description: p['description']?.toString() ?? '',
      price: (p['price'] as num?)?.toDouble() ?? 999.0,
      durationMonths: (p['durationMonths'] as num?)?.toInt() ?? 12,
      discountPercentage: (p['discountPercentage'] as num?)?.toInt() ?? 10,
      freeServicesCount: (p['freeServicesCount'] as num?)?.toInt() ?? 2,
    )).toList();
  }

  final ValueNotifier<UserMembership?> activeMembershipNotifier = ValueNotifier<UserMembership?>(null);

  bool get hasActiveMembership => activeMembershipNotifier.value != null;

  Future<bool> subscribe(String planId) async {
    final plan = availablePlans.firstWhere((p) => p.id == planId, orElse: () => availablePlans.first);
    await Future.delayed(const Duration(milliseconds: 300));

    final startDate = DateTime.now();
    final endDate = DateTime.now().add(const Duration(days: 365));

    activeMembershipNotifier.value = UserMembership(
      id: 'mem_${DateTime.now().millisecondsSinceEpoch}',
      planId: plan.id,
      planName: plan.name,
      startDate: startDate,
      endDate: endDate,
      status: 'ACTIVE',
      freeServicesRemaining: plan.freeServicesCount,
      discountPercentage: plan.discountPercentage,
    );

    return true;
  }
}
