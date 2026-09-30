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

  final List<AmcPlan> availablePlans = const [
    AmcPlan(
      id: 'plan_silver_amc',
      name: 'FixKaro Silver Shield AMC',
      description: '10% discount on all service visits + 2 free inspection calls per year',
      price: 999.0,
      durationMonths: 12,
      discountPercentage: 10,
      freeServicesCount: 2,
    ),
    AmcPlan(
      id: 'plan_gold_amc',
      name: 'FixKaro Gold Care AMC',
      description: '20% discount on all services + 4 free visits + priority technician dispatch',
      price: 1999.0,
      durationMonths: 12,
      discountPercentage: 20,
      freeServicesCount: 4,
    ),
  ];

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
