import 'package:flutter/material.dart';

enum WorkerNotificationType {
  newTask('New Task', Icons.assignment_add, Color(0xFF3B82F6)),
  statusUpdate('Status Update', Icons.update_rounded, Color(0xFF10B981)),
  announcement('Announcement', Icons.campaign_rounded, Color(0xFFF59E0B)),
  payout('Payout', Icons.account_balance_wallet_rounded, Color(0xFF8B5CF6));

  const WorkerNotificationType(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

class WorkerNotification {
  final String id;
  final String title;
  final String message;
  final WorkerNotificationType type;
  final DateTime timestamp;
  final bool isRead;
  final String? relatedTaskId;

  const WorkerNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.timestamp,
    this.isRead = false,
    this.relatedTaskId,
  });

  WorkerNotification copyWith({
    String? id,
    String? title,
    String? message,
    WorkerNotificationType? type,
    DateTime? timestamp,
    bool? isRead,
    String? relatedTaskId,
  }) {
    return WorkerNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      relatedTaskId: relatedTaskId ?? this.relatedTaskId,
    );
  }
}
