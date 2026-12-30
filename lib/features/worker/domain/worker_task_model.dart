import 'package:flutter/material.dart';

import '../../../core/services/localization_service.dart';
import '../../booking/domain/booking_model.dart' show BookingModel;

enum WorkerTaskStatus {
  pending('Pending', Color(0xFFF59E0B)),
  accepted('Accepted', Color(0xFF3B82F6)),
  onTheWay('On the Way', Color(0xFF8B5CF6)),
  inProgress('In Progress', Color(0xFFEC4899)),
  completed('Completed', Color(0xFF10B981)),
  rejected('Rejected', Color(0xFFEF4444));

  const WorkerTaskStatus(this.label, this.color);
  final String label;
  final Color color;
}

enum TaskPriority {
  high('High Priority', Color(0xFFEF4444)),
  medium('Medium', Color(0xFFF59E0B)),
  normal('Normal', Color(0xFF6B7280));

  const TaskPriority(this.label, this.color);
  final String label;
  final Color color;
}

class TaskTimelineEntry {
  final WorkerTaskStatus status;
  final String title;
  final String? description;
  final DateTime timestamp;

  const TaskTimelineEntry({
    required this.status,
    required this.title,
    this.description,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'status': status.name,
        'title': title,
        'description': description,
        'timestamp': timestamp.toIso8601String(),
      };

  factory TaskTimelineEntry.fromJson(Map<String, dynamic> json) =>
      TaskTimelineEntry(
        status: WorkerTaskStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => WorkerTaskStatus.pending,
        ),
        title: json['title'] as String,
        description: json['description'] as String?,
        timestamp: DateTime.parse(json['timestamp'] as String),
      );
}

class WorkerTask {
  final String id;
  final String taskNumber;
  final String title;
  final String category;
  final String description;
  final String clientName;
  final String clientPhone;
  final String address;
  final String city;
  final String pincode;
  final DateTime scheduledDate;
  final String timeSlot;
  final double estimatedEarnings;
  final TaskPriority priority;
  final WorkerTaskStatus status;
  final String? rejectReason;
  final String? completionNotes;
  final List<String> photoUrls;
  final List<TaskTimelineEntry> timeline;
  /// When non-null, the worker must accept before this UTC time or the job auto-expires.
  final DateTime? acceptanceExpiresAt;
  final double? distanceKm;
  final int? etaMinutes;
  final bool isExpress;
  final double? expressBonusPaise;
  final double? cancellationFeePaise;
  final String? paymentStatus;
  /// The customer's instructions for the job; null or empty when they left none.
  final String? customerNotes;

  const WorkerTask({
    required this.id,
    required this.taskNumber,
    required this.title,
    required this.category,
    required this.description,
    required this.clientName,
    required this.clientPhone,
    required this.address,
    required this.city,
    required this.pincode,
    required this.scheduledDate,
    required this.timeSlot,
    required this.estimatedEarnings,
    this.priority = TaskPriority.normal,
    this.status = WorkerTaskStatus.pending,
    this.rejectReason,
    this.completionNotes,
    this.photoUrls = const [],
    this.timeline = const [],
    this.acceptanceExpiresAt,
    this.distanceKm,
    this.etaMinutes,
    this.isExpress = false,
    this.expressBonusPaise,
    this.cancellationFeePaise,
    this.paymentStatus,
    this.customerNotes,
  });

  factory WorkerTask.fromBackendJson(Map<String, dynamic> json) {
    final rawStatus = json['status'] as String? ?? 'CONFIRMED';
    WorkerTaskStatus mappedStatus;
    switch (rawStatus) {
      case 'ASSIGNED':
        mappedStatus = WorkerTaskStatus.accepted;
        break;
      case 'WORKER_EN_ROUTE':
        mappedStatus = WorkerTaskStatus.onTheWay;
        break;
      case 'WORK_IN_PROGRESS':
        mappedStatus = WorkerTaskStatus.inProgress;
        break;
      case 'COMPLETED':
        mappedStatus = WorkerTaskStatus.completed;
        break;
      case 'CANCELLED':
      case 'DISPUTED':
        mappedStatus = WorkerTaskStatus.rejected;
        break;
      default:
        mappedStatus = WorkerTaskStatus.pending;
    }

    // Worker endpoints send only start/end (no timeSlot): build it, in the phone's own time zone
    DateTime? localTime(Object? raw) => raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    final start = localTime(json['scheduledStartTime']);
    final scheduledDate = start ?? DateTime.now();

    // The worker's own share; never the customer's bill (totalAmountPaise)
    final rawEarnings = json['estimatedEarningsPaise'] as num? ?? 0;
    final estimatedEarnings = rawEarnings > 0 ? (rawEarnings / 100.0) : 0.0;

    // Open jobs send only a coarse `area` until the worker accepts
    final addressObj = (json['address'] is Map ? json['address'] : json['area']) as Map<String, dynamic>?;
    final houseFlat = addressObj?['houseFlat'] as String? ?? '';
    final streetArea = addressObj?['streetArea'] as String? ?? '';
    final fullAddress = [houseFlat, streetArea].where((s) => s.isNotEmpty).join(', ');

    final items = json['items'] as List<dynamic>?;
    final firstItem = items != null && items.isNotEmpty ? items[0] as Map<String, dynamic>? : null;
    final title = firstItem?['title'] as String? ?? json['title'] as String? ?? '';
    final category = firstItem?['category'] as String? ?? json['category'] as String? ?? 'General';

    List<TaskTimelineEntry> timelineList = [];
    final rawTimeline = json['timeline'] as List<dynamic>?;
    if (rawTimeline != null && rawTimeline.isNotEmpty) {
      timelineList = rawTimeline.map((item) {
        final action = item['action'] as String? ?? 'STATUS_CHANGE';
        final createdAtStr = item['createdAt'] as String?;
        final dt = createdAtStr != null ? DateTime.tryParse(createdAtStr) ?? DateTime.now() : DateTime.now();
        return TaskTimelineEntry(
          status: _mapActionToTimelineStatus(action),
          title: _mapActionToTimelineTitle(action),
          timestamp: dt,
        );
      }).toList();
    }

    return WorkerTask(
      id: json['id'] as String? ?? '',
      taskNumber: json['bookingReference'] as String? ?? '',
      title: title,
      category: category,
      description: json['description'] as String? ?? '',
      clientName: json['clientName'] as String? ?? tr('worker.task.customer'),
      clientPhone: json['clientPhone'] as String? ?? '',
      address: fullAddress.isNotEmpty ? fullAddress : (json['address'] is String ? json['address'] as String : ''),
      city: addressObj?['city'] as String? ?? json['city'] as String? ?? '',
      pincode: addressObj?['pincode'] as String? ?? json['pincode'] as String? ?? '',
      scheduledDate: scheduledDate,
      timeSlot: start == null
          ? (json['timeSlot'] as String? ?? '')
          : BookingModel.formatTimeSlot(start, localTime(json['scheduledEndTime'])),
      estimatedEarnings: estimatedEarnings,
      status: mappedStatus,
      timeline: timelineList.isNotEmpty ? timelineList : const [],
      acceptanceExpiresAt: json['acceptanceTimeout'] != null
          ? DateTime.tryParse(json['acceptanceTimeout'] as String)
          : null,
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ??
          (json['distance_km'] as num?)?.toDouble(),
      etaMinutes: (json['etaMinutes'] as num?)?.toInt() ??
          (json['eta_minutes'] as num?)?.toInt(),
      isExpress: (json['isExpress'] as bool?) ??
          (json['is_express'] as bool?) ??
          false,
      expressBonusPaise: (json['expressFeePaise'] as num?)?.toDouble() ??
          (json['expressBonusPaise'] as num?)?.toDouble() ??
          (json['express_bonus_paise'] as num?)?.toDouble(),
      cancellationFeePaise: (json['cancellationFeePaise'] as num?)?.toDouble() ??
          (json['cancellation_fee_paise'] as num?)?.toDouble(),
      paymentStatus: json['paymentStatus'] as String? ??
          json['payment_status'] as String?,
      customerNotes: json['customerNotes'] as String?,
    );
  }

  static WorkerTaskStatus _mapActionToTimelineStatus(String action) {
    switch (action) {
      case 'WORKER_ACCEPTED_JOB':
      case 'ADMIN_WORKER_ASSIGNED':
      case 'WORKER_DISPATCH_ASSIGNED':
        return WorkerTaskStatus.accepted;
      case 'WORKER_EN_ROUTE':
        return WorkerTaskStatus.onTheWay;
      case 'WORK_IN_PROGRESS':
        return WorkerTaskStatus.inProgress;
      case 'COMPLETED':
        return WorkerTaskStatus.completed;
      case 'WORKER_CANCELLED_JOB':
      case 'WORKER_DECLINED_JOB':
        return WorkerTaskStatus.rejected;
      default:
        return WorkerTaskStatus.pending;
    }
  }

  static String _mapActionToTimelineTitle(String action) {
    switch (action) {
      case 'WORKER_ACCEPTED_JOB':
        return 'Job Accepted';
      case 'ADMIN_WORKER_ASSIGNED':
      case 'WORKER_DISPATCH_ASSIGNED':
        return 'Worker Assigned';
      case 'WORKER_EN_ROUTE':
        return 'En Route';
      case 'WORK_IN_PROGRESS':
        return 'Work In Progress';
      case 'COMPLETED':
        return 'Job Completed';
      case 'WORKER_CANCELLED_JOB':
        return 'Job Cancelled';
      case 'WORKER_DECLINED_JOB':
        return 'Job Declined';
      default:
        return 'Status Update';
    }
  }

  String get toBackendStatus {
    switch (status) {
      case WorkerTaskStatus.accepted:
        return 'ASSIGNED';
      case WorkerTaskStatus.onTheWay:
        return 'WORKER_EN_ROUTE';
      case WorkerTaskStatus.inProgress:
        return 'WORK_IN_PROGRESS';
      case WorkerTaskStatus.completed:
        return 'COMPLETED';
      case WorkerTaskStatus.rejected:
        return 'CANCELLED';
      case WorkerTaskStatus.pending:
        return 'ASSIGNING_WORKER';
    }
  }

  /// Whole rupees for display; "—" when the server sent no earning, never a made-up ₹0.
  String get earningsText => estimatedEarnings > 0 ? estimatedEarnings.toStringAsFixed(0) : '—';

  WorkerTask copyWith({
    String? id,
    String? taskNumber,
    String? title,
    String? category,
    String? description,
    String? clientName,
    String? clientPhone,
    String? address,
    String? city,
    String? pincode,
    DateTime? scheduledDate,
    String? timeSlot,
    double? estimatedEarnings,
    TaskPriority? priority,
    WorkerTaskStatus? status,
    String? rejectReason,
    String? completionNotes,
    List<String>? photoUrls,
    List<TaskTimelineEntry>? timeline,
    DateTime? acceptanceExpiresAt,
    double? distanceKm,
    int? etaMinutes,
    bool? isExpress,
    double? expressBonusPaise,
    double? cancellationFeePaise,
    String? paymentStatus,
    String? customerNotes,
  }) {
    return WorkerTask(
      id: id ?? this.id,
      taskNumber: taskNumber ?? this.taskNumber,
      title: title ?? this.title,
      category: category ?? this.category,
      description: description ?? this.description,
      clientName: clientName ?? this.clientName,
      clientPhone: clientPhone ?? this.clientPhone,
      address: address ?? this.address,
      city: city ?? this.city,
      pincode: pincode ?? this.pincode,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      timeSlot: timeSlot ?? this.timeSlot,
      estimatedEarnings: estimatedEarnings ?? this.estimatedEarnings,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      rejectReason: rejectReason ?? this.rejectReason,
      completionNotes: completionNotes ?? this.completionNotes,
      photoUrls: photoUrls ?? this.photoUrls,
      timeline: timeline ?? this.timeline,
      acceptanceExpiresAt: acceptanceExpiresAt ?? this.acceptanceExpiresAt,
      distanceKm: distanceKm ?? this.distanceKm,
      etaMinutes: etaMinutes ?? this.etaMinutes,
      isExpress: isExpress ?? this.isExpress,
      expressBonusPaise: expressBonusPaise ?? this.expressBonusPaise,
      cancellationFeePaise: cancellationFeePaise ?? this.cancellationFeePaise,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      customerNotes: customerNotes ?? this.customerNotes,
    );
  }

  WorkerTask minimizedForCache() {
    final isActive = status == WorkerTaskStatus.accepted ||
        status == WorkerTaskStatus.onTheWay ||
        status == WorkerTaskStatus.inProgress;
    if (isActive) return this;
    final maskedPhone = clientPhone.length >= 4
        ? '••••${clientPhone.substring(clientPhone.length - 4)}'
        : '••••';
    return copyWith(clientPhone: maskedPhone, address: city);
  }
}
