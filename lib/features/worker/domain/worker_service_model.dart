import 'package:flutter/material.dart';

/// Catalog of services a worker can offer. Easy to extend by adding entries here.
class WorkerServiceCategory {
  const WorkerServiceCategory({
    required this.id,
    required this.name,
    required this.icon,
    this.durationMinutes = 60,
    this.basePriceRupees = 499,
    this.estimatedPayoutRupees = 399,
  });

  final String id;
  final String name;
  final IconData icon;
  final int durationMinutes;
  final int basePriceRupees;
  final int estimatedPayoutRupees;

  static const List<WorkerServiceCategory> all = [
    WorkerServiceCategory(
      id: 'electrician',
      name: 'Electrician',
      icon: Icons.electrical_services_outlined,
    ),
    WorkerServiceCategory(
      id: 'plumber',
      name: 'Plumber',
      icon: Icons.plumbing_outlined,
    ),
    WorkerServiceCategory(
      id: 'ac_repair',
      name: 'AC Repair',
      icon: Icons.ac_unit_outlined,
    ),
    WorkerServiceCategory(
      id: 'appliance_repair',
      name: 'Appliance Repair',
      icon: Icons.kitchen_outlined,
    ),
    WorkerServiceCategory(
      id: 'carpenter',
      name: 'Carpenter',
      icon: Icons.carpenter_outlined,
    ),
    WorkerServiceCategory(
      id: 'painter',
      name: 'Painter',
      icon: Icons.format_paint_outlined,
    ),
    WorkerServiceCategory(
      id: 'cleaning',
      name: 'Cleaning',
      icon: Icons.cleaning_services_outlined,
    ),
    WorkerServiceCategory(
      id: 'pest_control',
      name: 'Pest Control',
      icon: Icons.pest_control_outlined,
    ),
    WorkerServiceCategory(
      id: 'home_tutor',
      name: 'Home Tutor',
      icon: Icons.school_outlined,
    ),
    WorkerServiceCategory(
      id: 'other',
      name: 'Other',
      icon: Icons.more_horiz_rounded,
    ),
  ];


  static List<WorkerServiceCategory> _dynamicCategories = [];

  static void updateFromBackend(List<Map<String, dynamic>> rawList) {
    if (rawList.isEmpty) return;
    _dynamicCategories = rawList.map((m) {
      final slug = m['slug']?.toString() ?? m['id']?.toString() ?? 'other';
      final name = m['name']?.toString() ?? m['title']?.toString() ?? 'Service';
      final duration = (m['durationMinutes'] as num?)?.toInt() ?? 60;
      final basePrice = (m['basePriceRupees'] as num?)?.toInt() ??
          ((m['basePricePaise'] as num?) != null ? ((m['basePricePaise'] as num) ~/ 100).toInt() : 499);
      final payout = ((basePrice * 80) ~/ 100);
      return WorkerServiceCategory(
        id: slug,
        name: name,
        icon: _resolveIcon(slug),
        durationMinutes: duration,
        basePriceRupees: basePrice,
        estimatedPayoutRupees: payout,
      );
    }).toList();
  }

  static IconData _resolveIcon(String slug) {
    switch (slug.toLowerCase()) {
      case 'electrician':
      case 'electrical':
        return Icons.electrical_services_outlined;
      case 'plumber':
      case 'plumbing':
        return Icons.plumbing_outlined;
      case 'ac':
      case 'ac_repair':
        return Icons.ac_unit_outlined;
      case 'appliance':
      case 'appliance_repair':
        return Icons.kitchen_outlined;
      case 'carpenter':
      case 'carpentry':
        return Icons.carpenter_outlined;
      case 'painter':
      case 'painting':
        return Icons.format_paint_outlined;
      case 'cleaning':
        return Icons.cleaning_services_outlined;
      case 'pest':
      case 'pest_control':
        return Icons.pest_control_outlined;
      case 'tutor':
      case 'home_tutor':
        return Icons.school_outlined;
      default:
        return Icons.handyman_outlined;
    }
  }

  static List<WorkerServiceCategory> get availableCategories =>
      _dynamicCategories.isNotEmpty ? _dynamicCategories : all;

  static WorkerServiceCategory? byId(String id) {
    for (final service in availableCategories) {
      if (service.id == id) return service;
    }

    for (final service in all) {
      if (service.id == id) return service;
    }
    return null;
  }

  static WorkerServiceCategory? byName(String name) {
    for (final service in all) {
      if (service.name.toLowerCase() == name.toLowerCase()) return service;
    }
    return null;
  }
}
