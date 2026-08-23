import 'package:flutter/material.dart';

/// Catalog of services a worker can offer. Easy to extend by adding entries here.
class WorkerServiceCategory {
  const WorkerServiceCategory({
    required this.id,
    required this.name,
    required this.icon,
  });

  final String id;
  final String name;
  final IconData icon;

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

  static WorkerServiceCategory? byId(String id) {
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
