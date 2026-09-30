import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../domain/worker_notification_model.dart';
import '../domain/worker_profile_model.dart';
import '../domain/worker_task_model.dart';
import '../domain/worker_validators.dart';
import '../services/worker_location_service.dart';
import 'worker_api_client.dart';

class WorkerRepository {
  WorkerRepository._internal({WorkerApiClient? apiClient}) {
    _api = apiClient ?? WorkerApiClient();
    tasksNotifier.addListener(() {
      WorkerLocationService.instance.syncWithTasks(tasksNotifier.value);
    });
    _initData();
  }

  static final WorkerRepository instance = WorkerRepository._internal();

  static const String _keyProfile = 'worker_profile_data';
  static const String _keyRegistered = 'worker_registration_complete';
  static const String _keyPendingPhone = 'worker_pending_phone';
  static const String _mockOtp = '123456';

  late final WorkerApiClient _api;
  WorkerApiClient get api => _api;

  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  final ValueNotifier<bool> isLoggedInNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<WorkerProfile> profileNotifier =
      ValueNotifier<WorkerProfile>(const WorkerProfile());

  final ValueNotifier<List<WorkerTask>> tasksNotifier =
      ValueNotifier<List<WorkerTask>>([]);

  final ValueNotifier<List<WorkerNotification>> notificationsNotifier =
      ValueNotifier<List<WorkerNotification>>([]);

  bool get isRegistered {
    return _storage.getString(_keyRegistered) == 'true' ||
        profileNotifier.value.isRegistrationComplete;
  }

  int get profileCompletionPercent => profileNotifier.value.profileCompletionPercent;

  List<WorkerTask> get todaysJobs {
    final today = DateTime.now();
    return tasksNotifier.value.where((task) {
      return task.scheduledDate.year == today.year &&
          task.scheduledDate.month == today.month &&
          task.scheduledDate.day == today.day &&
          task.status != WorkerTaskStatus.completed &&
          task.status != WorkerTaskStatus.rejected;
    }).toList();
  }

  void _initData() {
    isLoggedInNotifier.value =
        _api.accessToken != null && _api.accessToken!.isNotEmpty;

    _loadProfileFromStorage();

    if (isLoggedInNotifier.value && isRegistered) {
      refreshProfileFromBackend();
    }

    notificationsNotifier.value = [];
  }

  void _loadProfileFromStorage() {
    final profileJson = _storage.getJson(_keyProfile);
    if (profileJson != null) {
      profileNotifier.value = WorkerProfile.fromJson(profileJson);
    }
  }

  Future<void> _persistProfile(WorkerProfile profile) async {
    profileNotifier.value = profile;
    await _storage.setJson(_keyProfile, profile.toJson());
  }

  bool _canUseMockFallback(ApiException error) {
    if (kReleaseMode) return false;
    // 0/408 = offline/timeout; 400 = Flutter test harness blocking HTTP.
    return error.statusCode == 0 ||
        error.statusCode == 408 ||
        error.statusCode == 400;
  }

  String _deriveWorkerCode(String id) {
    final digits = id.replaceAll(RegExp(r'\D'), '').padLeft(4, '0');
    final suffix =
        digits.length > 4 ? digits.substring(digits.length - 4) : digits;
    final code = 'WRK-$suffix';
    return code.length > 8 ? code.substring(code.length - 8) : code;
  }

  Future<bool> requestOtp(String phone) async {
    final error = WorkerValidators.validateMobile(phone);
    if (error != null) return false;

    final formatted = WorkerValidators.formatMobile(phone);

    try {
      await _api.requestOtp(formatted);
      await _storage.setString(_keyPendingPhone, formatted);
      return true;
    } on ApiException catch (e) {
      if (_canUseMockFallback(e)) {
        await Future.delayed(const Duration(milliseconds: 400));
        await _storage.setString(_keyPendingPhone, formatted);
        return true;
      }
      debugPrint('WorkerRepository: requestOtp failed: $e');
      return false;
    }
  }

  Future<bool> resendOtp(String phone) async {
    return requestOtp(phone);
  }

  Future<bool> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final phoneError = WorkerValidators.validateMobile(phone);
    final otpError = WorkerValidators.validateOtp(otp);
    if (phoneError != null || otpError != null) return false;

    final formatted = WorkerValidators.formatMobile(phone);

    try {
      final data = await _api.verifyOtp(phone: formatted, otp: otp.trim());
      final userJson = data['user'] as Map<String, dynamic>;
      final tokensJson = data['tokens'] as Map<String, dynamic>;
      final user = WorkerAuthUser.fromJson(userJson);

      await _api.saveAuthSession(
        user: user,
        accessToken: tokensJson['accessToken'] as String,
        refreshToken: tokensJson['refreshToken'] as String,
      );
      isLoggedInNotifier.value = true;

      if (user.role == 'WORKER') {
        await refreshProfileFromBackend();
        if (profileNotifier.value.phone.isEmpty) {
          await _persistProfile(
            profileNotifier.value.copyWith(phone: formatted),
          );
        }
      } else {
        await _persistProfile(
          profileNotifier.value.copyWith(phone: formatted),
        );
      }

      return true;
    } on ApiException catch (e) {
      if (_canUseMockFallback(e)) {
        return _verifyOtpMock(formatted: formatted, otp: otp.trim());
      }
      debugPrint('WorkerRepository: verifyOtp failed: $e');
      return false;
    }
  }

  Future<bool> _verifyOtpMock({
    required String formatted,
    required String otp,
  }) async {
    await Future.delayed(const Duration(milliseconds: 400));
    if (otp != _mockOtp) return false;

    await _storage.setString(WorkerApiClient.keyAccessToken, 'wrk_mock_session_token');
    await _storage.setString(WorkerApiClient.keyUserId, 'wrk-mock-${formatted.replaceAll(RegExp(r'\D'), '').substring(2)}');
    isLoggedInNotifier.value = true;

    if (isRegistered) {
      _loadProfileFromStorage();
      if (profileNotifier.value.phone.isEmpty) {
        await _persistProfile(
          profileNotifier.value.copyWith(phone: formatted),
        );
      }
    } else {
      await _persistProfile(
        profileNotifier.value.copyWith(phone: formatted),
      );
    }

    return true;
  }

  Future<void> refreshProfileFromBackend() async {
    if (!isLoggedInNotifier.value) return;

    try {
      final data = await _api.fetchProfile();
      final phone = _api.getStoredUser()?.phone ?? profileNotifier.value.phone;
      final merged = _mergeBackendProfile(data, phone: phone);
      await _persistProfile(merged);
      await _storage.setString(_keyRegistered, 'true');
    } on ApiException catch (e) {
      if (e.statusCode == 403 || e.statusCode == 404) return;
      debugPrint('WorkerRepository: refreshProfileFromBackend failed: $e');
    }
  }

  WorkerProfile _mergeBackendProfile(
    Map<String, dynamic> data, {
    required String phone,
  }) {
    final local = profileNotifier.value;
    final backendId = data['id'] as String? ?? '';
    final workerCode = local.workerCode.isNotEmpty
        ? local.workerCode
        : _deriveWorkerCode(backendId);

    final rawServices = data['selectedServices'] as List<dynamic>?;
    final services = rawServices != null
        ? rawServices.map((e) => e.toString()).toList()
        : local.selectedServices;

    DateTime? dob = local.dateOfBirth;
    if (data['dateOfBirth'] != null) {
      try {
        dob = DateTime.parse(data['dateOfBirth'].toString());
      } catch (_) {}
    }

    return local.copyWith(
      id: data['userId'] as String? ?? backendId,
      workerCode: workerCode,
      name: data['fullName'] as String? ?? local.name,
      phone: phone.isNotEmpty ? phone : local.phone,
      avatarUrl: data['avatarUrl'] as String? ?? local.avatarUrl,
      dateOfBirth: dob,
      gender: data['gender'] as String? ?? local.gender,
      address: data['address'] as String? ?? local.address,
      currentCity: data['city'] as String? ?? local.currentCity,
      pincode: data['pincode'] as String? ?? local.pincode,
      selectedServices: services,
      isOnline: data['isOnline'] as bool? ?? local.isOnline,
      rating: (data['ratingAvg'] as num?)?.toDouble() ?? local.rating,
      totalJobsCompleted: data['totalJobs'] as int? ?? local.totalJobsCompleted,
      isRegistrationComplete: true,
    );
  }

  Future<bool> completeRegistration({
    required String name,
    required String phone,
    required String email,
    required String avatarUrl,
    required DateTime dateOfBirth,
    required String gender,
    required String address,
    required String city,
    required String pincode,
    required List<String> selectedServices,
  }) async {
    final workerId = _api.getStoredUser()?.id ??
        _storage.getString(WorkerApiClient.keyUserId) ??
        'wrk-${DateTime.now().millisecondsSinceEpoch}';
    final workerCode = _deriveWorkerCode(workerId);

    final profile = WorkerProfile(
      id: workerId,
      workerCode: workerCode,
      name: name.trim(),
      phone: WorkerValidators.formatMobile(phone),
      email: email.trim(),
      avatarUrl: avatarUrl,
      dateOfBirth: dateOfBirth,
      gender: gender,
      address: address.trim(),
      pincode: pincode.trim(),
      currentCity: city.trim(),
      selectedServices: selectedServices,
      isOnline: false,
      isRegistrationComplete: true,
      rating: 0,
      totalJobsCompleted: 0,
      todayEarnings: 0,
      weekEarnings: 0,
    );

    await _persistProfile(profile);
    await _storage.setString(_keyRegistered, 'true');

    if (isLoggedInNotifier.value) {
      try {
        final data = await _api.completeOnboarding(
          fullName: name.trim(),
          email: email.trim(),
          avatarUrl: avatarUrl,
          dateOfBirth: dateOfBirth,
          gender: gender,
          address: address.trim(),
          city: city.trim(),
          pincode: pincode.trim(),
          selectedServices: selectedServices,
        );
        final merged = _mergeBackendProfile(data, phone: WorkerValidators.formatMobile(phone));
        await _persistProfile(merged);
      } catch (e) {
        debugPrint('WorkerRepository: completeRegistration API call failed: $e');
      }
    }

    notificationsNotifier.value = [];
    await refreshProfileFromBackend();
    return true;
  }

  Future<bool> login({
    required String identifier,
    required String passwordOrOtp,
  }) async {
    return verifyOtp(phone: identifier, otp: passwordOrOtp);
  }

  Future<void> logout() async {
    await _api.logout();
    await _storage.remove(_keyPendingPhone);
    await _storage.remove(_keyProfile);
    await _storage.remove(_keyRegistered);
    profileNotifier.value = const WorkerProfile();
    tasksNotifier.value = [];
    notificationsNotifier.value = [];
    isLoggedInNotifier.value = false;
  }

  void toggleAvailability(bool isOnline) {
    final updated = profileNotifier.value.copyWith(isOnline: isOnline);
    profileNotifier.value = updated;
    _storage.setJson(_keyProfile, updated.toJson());

    if (!isLoggedInNotifier.value) return;

    _api.updateAvailability(isOnline).then(
      (_) {},
      onError: (Object e) {
        debugPrint('WorkerRepository: toggleAvailability sync failed: $e');
      },
    );
  }

  Future<void> updateProfile({
    String? name,
    String? phone,
    String? email,
    String? avatarUrl,
    DateTime? dateOfBirth,
    String? gender,
    String? address,
    String? city,
    String? pincode,
    List<String>? selectedServices,
  }) async {
    final updated = profileNotifier.value.copyWith(
      name: name,
      phone: phone != null ? WorkerValidators.formatMobile(phone) : null,
      email: email,
      avatarUrl: avatarUrl,
      dateOfBirth: dateOfBirth,
      gender: gender,
      address: address,
      currentCity: city,
      pincode: pincode,
      selectedServices: selectedServices,
    );
    await _persistProfile(updated);

    if (isLoggedInNotifier.value) {
      try {
        final data = await _api.updateProfile(
          fullName: name,
          email: email,
          avatarUrl: avatarUrl,
          dateOfBirth: dateOfBirth,
          gender: gender,
          address: address,
          city: city,
          pincode: pincode,
          selectedServices: selectedServices,
        );
        final merged = _mergeBackendProfile(data, phone: updated.phone);
        await _persistProfile(merged);
      } catch (e) {
        debugPrint('WorkerRepository: updateProfile API call failed: $e');
      }
    }
  }

  /// Explicit testing helper — NEVER invoked automatically in runtime.
  /// Backend is the sole source of truth for tasks.
  @visibleForTesting
  void loadMockTasksForTesting() {
    if (tasksNotifier.value.isNotEmpty) return;

    final now = DateTime.now();
    tasksNotifier.value = [
      WorkerTask(
        id: 'tsk-001',
        taskNumber: 'TSK-9401',
        title: 'Emergency Pipe Burst & Leak Fix',
        category: 'Plumbing',
        description:
            'Main supply pipe leakage in bathroom wall. Urgent repair needed to prevent flooding.',
        clientName: 'Rahul Verma',
        clientPhone: '+91 98111 22334',
        address: 'Flat 402, Block B, Silver Oak Apartments, Sector 62',
        city: 'Noida',
        pincode: '201301',
        scheduledDate: now,
        timeSlot: '09:00 AM - 11:00 AM',
        estimatedEarnings: 650.0,
        priority: TaskPriority.high,
        status: WorkerTaskStatus.pending,
        timeline: [
          TaskTimelineEntry(
            status: WorkerTaskStatus.pending,
            title: 'Task Assigned',
            description: 'System automatically matched and assigned this job.',
            timestamp: now.subtract(const Duration(minutes: 25)),
          ),
        ],
      ),
      WorkerTask(
        id: 'tsk-002',
        taskNumber: 'TSK-9402',
        title: 'Water Heater Installation & Wiring',
        category: 'Plumbing & Electrical',
        description: 'Install 25L Instant Geyser with new inlet/outlet pipes.',
        clientName: 'Priya Sundaram',
        clientPhone: '+91 98222 33445',
        address: 'Villa 14, Palm Meadows, Whitefield',
        city: 'Bangalore',
        pincode: '560066',
        scheduledDate: now,
        timeSlot: '12:00 PM - 02:00 PM',
        estimatedEarnings: 550.0,
        priority: TaskPriority.medium,
        status: WorkerTaskStatus.accepted,
        timeline: [
          TaskTimelineEntry(
            status: WorkerTaskStatus.pending,
            title: 'Task Assigned',
            timestamp: now.subtract(const Duration(hours: 2)),
          ),
          TaskTimelineEntry(
            status: WorkerTaskStatus.accepted,
            title: 'Job Accepted',
            timestamp: now.subtract(const Duration(hours: 1, minutes: 40)),
          ),
        ],
      ),
      WorkerTask(
        id: 'tsk-003',
        taskNumber: 'TSK-9403',
        title: 'Kitchen Sink Drain Clog Removal',
        category: 'Plumbing',
        description: 'Heavy grease blockage in kitchen sink drainage line.',
        clientName: 'Amit Saxena',
        clientPhone: '+91 98333 44556',
        address: 'House 88, Lane 4, Green Park Extension',
        city: 'New Delhi',
        pincode: '110016',
        scheduledDate: now,
        timeSlot: '03:00 PM - 05:00 PM',
        estimatedEarnings: 400.0,
        priority: TaskPriority.normal,
        status: WorkerTaskStatus.inProgress,
        timeline: [
          TaskTimelineEntry(
            status: WorkerTaskStatus.inProgress,
            title: 'Work Started',
            timestamp: now.subtract(const Duration(minutes: 15)),
          ),
        ],
      ),
    ];
  }

  Future<WorkerTask?> fetchActiveJobFromBackend() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchActiveJob();
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null) {
        final activeTask = WorkerTask.fromBackendJson(data);
        // Replace or prepend active task
        final withoutThis = tasksNotifier.value.where((t) => t.id != activeTask.id).toList();
        tasksNotifier.value = [activeTask, ...withoutThis];
        return activeTask;
      } else {
        // If server confirms no active job, clear any active/assigned task from local state
        tasksNotifier.value = tasksNotifier.value.where((t) =>
            t.status != WorkerTaskStatus.accepted &&
            t.status != WorkerTaskStatus.onTheWay &&
            t.status != WorkerTaskStatus.inProgress).toList();
        return null;
      }
    } catch (e) {
      debugPrint('WorkerRepository: fetchActiveJobFromBackend failed: $e');
      return null;
    }
  }

  Future<List<WorkerTask>> fetchJobHistoryFromBackend({String? statusFilter}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobHistory(status: statusFilter);
      final data = res['data'] as List<dynamic>? ?? [];
      return data
          .map((item) => WorkerTask.fromBackendJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobHistoryFromBackend failed: $e');
      return [];
    }
  }

  Future<void> refreshTasksFromBackend() async {
    if (!isLoggedInNotifier.value) return;
    await fetchActiveJobFromBackend();
    await fetchEligibleJobsFromBackend();
  }

  Future<List<WorkerTask>> fetchEligibleJobsFromBackend() async {
    if (!isLoggedInNotifier.value) return tasksNotifier.value;
    try {
      final res = await _api.fetchEligibleJobs();
      final data = res['data'] as List<dynamic>? ?? [];
      final fetchedTasks = data
          .map((item) => WorkerTask.fromBackendJson(item as Map<String, dynamic>))
          .toList();

      if (fetchedTasks.isNotEmpty) {
        final existingIds = fetchedTasks.map((t) => t.id).toSet();
        final remaining = tasksNotifier.value.where((t) => !existingIds.contains(t.id)).toList();
        tasksNotifier.value = [...fetchedTasks, ...remaining];
      }
      return tasksNotifier.value;
    } catch (e) {
      debugPrint('WorkerRepository: fetchEligibleJobsFromBackend failed: $e');
      return tasksNotifier.value;
    }
  }

  Future<WorkerTask?> fetchJobDetailsFromBackend(String jobId) async {
    if (!isLoggedInNotifier.value) return getTaskById(jobId);
    try {
      final res = await _api.fetchJobDetails(jobId);
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null) {
        final task = WorkerTask.fromBackendJson(data);
        tasksNotifier.value = tasksNotifier.value.map((t) => t.id == jobId ? task : t).toList();
        if (!tasksNotifier.value.any((t) => t.id == jobId)) {
          tasksNotifier.value = [...tasksNotifier.value, task];
        }
        return task;
      }
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobDetailsFromBackend failed: $e');
    }
    return getTaskById(jobId);
  }

  WorkerTask? getTaskById(String id) {
    try {
      return tasksNotifier.value.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<bool> acceptTask(String taskId) async {
    final now = DateTime.now();

    if (isLoggedInNotifier.value) {
      try {
        await _api.acceptJob(taskId);
      } catch (e) {
        debugPrint('WorkerRepository: acceptTask API failed: $e');
      }
    }

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.accepted,
            title: 'Job Accepted',
            description: 'You accepted this booking.',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.accepted,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();
    return true;
  }

  Future<bool> rejectTask(String taskId, String reason) async {
    final now = DateTime.now();

    if (isLoggedInNotifier.value) {
      try {
        await _api.declineJob(taskId);
      } catch (e) {
        debugPrint('WorkerRepository: declineJob API failed: $e');
      }
    }

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.rejected,
            title: 'Job Rejected',
            description: 'Reason: $reason',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.rejected,
          rejectReason: reason,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();
    return true;
  }

  Future<bool> cancelTask(String taskId, String reason) async {
    final now = DateTime.now();

    if (isLoggedInNotifier.value) {
      try {
        await _api.cancelJob(taskId, reason: reason);
      } catch (e) {
        debugPrint('WorkerRepository: cancelJob API failed: $e');
      }
    }

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.rejected,
            title: 'Job Cancelled / Exception Reported',
            description: 'Reason: $reason',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.rejected,
          rejectReason: reason,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();
    return true;
  }

  Future<bool> startTransit(String taskId) async {
    final now = DateTime.now();

    if (isLoggedInNotifier.value) {
      try {
        await _api.updateJobStatus(taskId, 'WORKER_EN_ROUTE');
      } catch (e) {
        debugPrint('WorkerRepository: startTransit API failed: $e');
      }
    }

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.onTheWay,
            title: 'En Route to Client',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.onTheWay,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();
    return true;
  }

  Future<bool> startTask(String taskId, {String startJobOtp = '1234'}) async {
    final now = DateTime.now();

    if (isLoggedInNotifier.value) {
      try {
        await _api.updateJobStatus(taskId, 'WORK_IN_PROGRESS', startJobOtp: startJobOtp);
      } catch (e) {
        debugPrint('WorkerRepository: startTask API failed: $e');
        if (e is ApiException && !_canUseMockFallback(e)) {
          return false;
        }
      }
    }

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.inProgress,
            title: 'Work In Progress',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.inProgress,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();
    return true;
  }

  Future<bool> completeTask({
    required String taskId,
    required String notes,
    List<String> photoUrls = const [],
  }) async {
    final now = DateTime.now();
    double earnedAmount = 0.0;

    if (isLoggedInNotifier.value) {
      try {
        await _api.updateJobStatus(taskId, 'COMPLETED');
      } catch (e) {
        debugPrint('WorkerRepository: completeTask API failed: $e');
      }
    }

    final existingTask = getTaskById(taskId);
    final isAlreadyCompletedLocally = existingTask?.status == WorkerTaskStatus.completed;

    tasksNotifier.value = tasksNotifier.value.map((task) {
      if (task.id == taskId) {
        if (!isAlreadyCompletedLocally) {
          earnedAmount = task.estimatedEarnings;
        }
        final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
          ..add(TaskTimelineEntry(
            status: WorkerTaskStatus.completed,
            title: 'Job Completed',
            description: notes.isNotEmpty ? notes : 'Service successfully finished.',
            timestamp: now,
          ));
        return task.copyWith(
          status: WorkerTaskStatus.completed,
          completionNotes: notes,
          photoUrls: photoUrls,
          timeline: newTimeline,
        );
      }
      return task;
    }).toList();

    if (!isAlreadyCompletedLocally && earnedAmount > 0) {
      final current = profileNotifier.value;
      final updatedProfile = current.copyWith(
        todayEarnings: current.todayEarnings + earnedAmount,
        weekEarnings: current.weekEarnings + earnedAmount,
        totalJobsCompleted: current.totalJobsCompleted + 1,
      );
      profileNotifier.value = updatedProfile;
      _storage.setJson(_keyProfile, updatedProfile.toJson());
    }
    return true;
  }

  Future<List<WorkerNotification>> fetchNotificationsFromBackend() async {
    if (!isLoggedInNotifier.value) return notificationsNotifier.value;
    try {
      final res = await _api.fetchNotifications();
      final data = res['data'] as List<dynamic>? ?? [];
      final fetched = data.map((item) {
        final map = item as Map<String, dynamic>;
        final tsStr = map['timestamp'] as String?;
        final ts = tsStr != null ? DateTime.tryParse(tsStr) ?? DateTime.now() : DateTime.now();
        return WorkerNotification(
          id: map['id'] as String? ?? '',
          title: map['action'] as String? ?? 'Notification',
          message: map['message'] as String? ?? 'New job event update.',
          type: WorkerNotificationType.statusUpdate,
          timestamp: ts,
          isRead: map['read'] as bool? ?? false,
          relatedTaskId: map['jobId'] as String?,
        );
      }).toList();

      notificationsNotifier.value = fetched;
      return fetched;
    } catch (e) {
      debugPrint('WorkerRepository: fetchNotificationsFromBackend failed: $e');
      return notificationsNotifier.value;
    }
  }

  Future<void> markNotificationAsRead(String id) async {
    notificationsNotifier.value = notificationsNotifier.value.map((n) {
      if (n.id == id) return n.copyWith(isRead: true);
      return n;
    }).toList();
    if (isLoggedInNotifier.value) {
      try {
        await _api.markNotificationRead(id);
      } catch (e) {
        debugPrint('WorkerRepository: markNotificationRead API failed: $e');
      }
    }
  }

  Future<void> markAllNotificationsAsRead() async {
    notificationsNotifier.value = notificationsNotifier.value
        .map((n) => n.copyWith(isRead: true))
        .toList();
    if (isLoggedInNotifier.value) {
      try {
        await _api.markAllNotificationsRead();
      } catch (e) {
        debugPrint('WorkerRepository: markAllNotificationsRead API failed: $e');
      }
    }
  }

  Future<bool> registerFcmToken(String token) async {
    if (!isLoggedInNotifier.value || token.isEmpty) return false;
    try {
      await _api.registerFcmToken(token);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: registerFcmToken failed: $e');
      return false;
    }
  }

  int get pendingTasksCount =>
      tasksNotifier.value.where((t) => t.status == WorkerTaskStatus.pending).length;

  int get activeTasksCount => tasksNotifier.value
      .where((t) =>
          t.status == WorkerTaskStatus.accepted ||
          t.status == WorkerTaskStatus.onTheWay ||
          t.status == WorkerTaskStatus.inProgress)
      .length;

  int get completedTasksCount => tasksNotifier.value
      .where((t) => t.status == WorkerTaskStatus.completed)
      .length;

  int get unreadNotificationsCount =>
      notificationsNotifier.value.where((n) => !n.isRead).length;

  Future<Map<String, dynamic>?> submitKycDocument({
    required String documentType,
    required String documentNumber,
    String? documentUrl,
  }) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.submitKycDocument(
        documentType: documentType,
        documentNumber: documentNumber,
        documentUrl: documentUrl,
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: submitKycDocument failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchKycStatus() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchKycStatus();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchKycStatus failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchServiceAreas() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchServiceAreas();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchServiceAreas failed: $e');
      return [];
    }
  }

  Future<bool> addServiceArea({
    required String city,
    required String areaName,
    required String pincode,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addServiceArea(city: city, areaName: areaName, pincode: pincode);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addServiceArea failed: $e');
      return false;
    }
  }

  Future<bool> removeServiceArea(String areaId) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.removeServiceArea(areaId);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: removeServiceArea failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPayouts() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchPayouts();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchPayouts failed: $e');
      return [];
    }
  }

  Future<bool> requestPayout({required double amountInRupees}) async {
    if (!isLoggedInNotifier.value || amountInRupees <= 0) return false;
    try {
      final amountPaise = (amountInRupees * 100).toInt();
      await _api.requestPayout(amountPaise: amountPaise);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: requestPayout failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchPaymentAccount() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPaymentAccount();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentAccount failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPaymentMethods() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchPaymentMethods();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentMethods failed: $e');
      return [];
    }
  }

  Future<bool> addPaymentMethod({
    required String type,
    String? details,
    String? accountNumber,
    String? ifsc,
    String? accountHolderName,
    bool? isDefault,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addPaymentMethod(
        type: type,
        details: details,
        accountNumber: accountNumber,
        ifsc: ifsc,
        accountHolderName: accountHolderName,
        isDefault: isDefault,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addPaymentMethod failed: $e');
      return false;
    }
  }

  Future<bool> updatePaymentMethod(String id, {bool? isDefault}) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updatePaymentMethod(id, isDefault: isDefault);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updatePaymentMethod failed: $e');
      return false;
    }
  }

  Future<bool> deletePaymentMethod(String id) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.deletePaymentMethod(id);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: deletePaymentMethod failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPaymentPayouts() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchPaymentPayouts();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentPayouts failed: $e');
      return [];
    }
  }

  Future<bool> createPaymentPayout({
    required double amountInRupees,
    String? payoutMethodId,
  }) async {
    if (!isLoggedInNotifier.value || amountInRupees <= 0) return false;
    try {
      final amountPaise = (amountInRupees * 100).toInt();
      await _api.createPaymentPayout(amountPaise: amountPaise, payoutMethodId: payoutMethodId);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: createPaymentPayout failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchPaymentPayoutById(String id) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPaymentPayoutById(id);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentPayoutById failed: $e');
      return null;
    }
  }

  Future<bool> createJobExpense(
    String jobId, {
    required double amountInRupees,
    required String description,
    String? category,
  }) async {
    if (!isLoggedInNotifier.value || amountInRupees <= 0) return false;
    try {
      final amountPaise = (amountInRupees * 100).toInt();
      await _api.createJobExpense(
        jobId,
        amountPaise: amountPaise,
        description: description,
        category: category,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: createJobExpense failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchJobExpenses(String jobId) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobExpenses(jobId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobExpenses failed: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> fetchExpenseById(String id) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchExpenseById(id);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchExpenseById failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchJobChecklist(String jobId) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobChecklist(jobId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobChecklist failed: $e');
      return [];
    }
  }

  Future<bool> updateJobChecklistItem(
    String jobId,
    String itemId, {
    required bool completed,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateJobChecklistItem(jobId, itemId, completed: completed);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateJobChecklistItem failed: $e');
      return false;
    }
  }

  Future<bool> attachJobProof(
    String jobId, {
    required String fileUrl,
    String? proofType,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.attachJobProof(jobId, fileUrl: fileUrl, proofType: proofType);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: attachJobProof failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchJobProof(String jobId) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobProof(jobId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobProof failed: $e');
      return [];
    }
  }

  // Professional Profile
  Future<Map<String, dynamic>?> fetchProfessionalProfile() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchProfessionalProfile();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchProfessionalProfile failed: $e');
      return null;
    }
  }

  Future<bool> updateProfessionalProfile({
    String? headline,
    String? bio,
    int? yearsExperience,
    List<String>? languages,
    List<String>? skillTags,
    String? serviceDescription,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateProfessionalProfile(
        headline: headline,
        bio: bio,
        yearsExperience: yearsExperience,
        languages: languages,
        skillTags: skillTags,
        serviceDescription: serviceDescription,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateProfessionalProfile failed: $e');
      return false;
    }
  }

  // Ratings & Reviews
  Future<Map<String, dynamic>?> fetchRatingsSummary() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchRatingsSummary();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchRatingsSummary failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRatingsList() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchRatingsList();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchRatingsList failed: $e');
      return [];
    }
  }

  // Support Tickets
  Future<Map<String, dynamic>?> createSupportTicket({
    required String category,
    required String subject,
    required String description,
    String? bookingId,
    String? priority,
  }) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.createSupportTicket(
        category: category,
        subject: subject,
        description: description,
        bookingId: bookingId,
        priority: priority,
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: createSupportTicket failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSupportTickets() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchSupportTickets();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSupportTickets failed: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> fetchSupportTicketById(String id) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchSupportTicketById(id);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchSupportTicketById failed: $e');
      return null;
    }
  }

  Future<bool> addSupportTicketMessage(String ticketId, String messageText) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addSupportTicketMessage(ticketId, messageText);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addSupportTicketMessage failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSupportTicketMessages(String ticketId) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchSupportTicketMessages(ticketId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSupportTicketMessages failed: $e');
      return [];
    }
  }

  // Analytics & Earnings (Feature 2)
  Future<Map<String, dynamic>?> fetchAnalyticsDashboard({
    String? period,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPerformanceDashboard(
        period: period,
        startDate: startDate?.toIso8601String(),
        endDate: endDate?.toIso8601String(),
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchAnalyticsDashboard failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchEarningsTransactions({
    String? period,
    DateTime? startDate,
    DateTime? endDate,
    int? page,
  }) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchPerformanceDashboard(
        period: period,
        startDate: startDate?.toIso8601String(),
        endDate: endDate?.toIso8601String(),
      ); // reuse endpoint proxy; backend serves /earnings/transactions
      final list = (res['transactions'] ?? res['data']) as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchEarningsTransactions failed: $e');
      return [];
    }
  }

  // Performance Dashboard
  Future<Map<String, dynamic>?> fetchPerformanceDashboard({
    String? period,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPerformanceDashboard(
        period: period,
        startDate: startDate?.toIso8601String(),
        endDate: endDate?.toIso8601String(),
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPerformanceDashboard failed: $e');
      return null;
    }
  }

  // Referral & Rewards
  Future<String?> fetchReferralCode() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchReferralCode();
      final data = res['data'] as Map<String, dynamic>?;
      return data?['referralCode'] as String?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchReferralCode failed: $e');
      return null;
    }
  }

  Future<bool> applyReferralCode(String code) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.applyReferralCode(code);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: applyReferralCode failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchReferrals() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchReferrals();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchReferrals failed: $e');
      return null;
    }
  }

  // Incentives & Bonuses
  Future<List<Map<String, dynamic>>> fetchIncentives() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchIncentives();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchIncentives failed: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> fetchIncentiveById(String id) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchIncentiveById(id);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchIncentiveById failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchIncentiveHistory() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchIncentiveHistory();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchIncentiveHistory failed: $e');
      return [];
    }
  }

  // Account & Security Management
  Future<List<Map<String, dynamic>>> fetchSessions() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchSessions();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSessions failed: $e');
      return [];
    }
  }

  Future<bool> revokeSession(String sessionId) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.revokeSession(sessionId);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: revokeSession failed: $e');
      return false;
    }
  }

  Future<bool> revokeOtherSessions() async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.revokeOtherSessions();
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: revokeOtherSessions failed: $e');
      return false;
    }
  }

  Future<bool> deactivateAccount() async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.deactivateAccount();
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: deactivateAccount failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> requestAccountDeletion({String? reason}) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.requestAccountDeletion(reason: reason);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: requestAccountDeletion failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchAccountDeletionStatus() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchAccountDeletionStatus();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchAccountDeletionStatus failed: $e');
      return null;
    }
  }

  Future<bool> cancelAccountDeletion() async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.cancelAccountDeletion();
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: cancelAccountDeletion failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSecurityLogs() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchSecurityLogs();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSecurityLogs failed: $e');
      return [];
    }
  }

  // Certificates & Licenses
  Future<List<Map<String, dynamic>>> fetchCertificates() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchCertificates();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchCertificates failed: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> createCertificate(Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.createCertificate(data);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: createCertificate failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchCertificateById(String id) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchCertificateById(id);
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchCertificateById failed: $e');
      return null;
    }
  }

  Future<bool> updateCertificate(String id, Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateCertificate(id, data);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateCertificate failed: $e');
      return false;
    }
  }

  Future<bool> deleteCertificate(String id) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.deleteCertificate(id);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: deleteCertificate failed: $e');
      return false;
    }
  }

  // Detailed Schedule & Calendar
  Future<Map<String, dynamic>?> fetchSchedule() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchSchedule();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchSchedule failed: $e');
      return null;
    }
  }

  Future<bool> updateWeeklySchedule(Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateWeeklySchedule(data);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateWeeklySchedule failed: $e');
      return false;
    }
  }

  Future<bool> addScheduleBreak(Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addScheduleBreak(data);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addScheduleBreak failed: $e');
      return false;
    }
  }

  Future<bool> deleteScheduleBreak(String id) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.deleteScheduleBreak(id);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: deleteScheduleBreak failed: $e');
      return false;
    }
  }

  Future<bool> addBlockedDate(Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addBlockedDate(data);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addBlockedDate failed: $e');
      return false;
    }
  }

  Future<bool> deleteBlockedDate(String id) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.deleteBlockedDate(id);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: deleteBlockedDate failed: $e');
      return false;
    }
  }

  Future<bool> addCustomAvailability(Map<String, dynamic> data) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.addCustomAvailability(data);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: addCustomAvailability failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchUpcomingSchedule() async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchUpcomingSchedule();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchUpcomingSchedule failed: $e');
      return [];
    }
  }

  // Job Communication
  Future<List<Map<String, dynamic>>> fetchJobChatMessages(String jobId) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobChatMessages(jobId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobChatMessages failed: $e');
      return [];
    }
  }

  Future<bool> sendJobChatMessage(String jobId, String messageText, {String? attachmentUrl}) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.sendJobChatMessage(jobId, messageText, attachmentUrl: attachmentUrl);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: sendJobChatMessage failed: $e');
      return false;
    }
  }

  Future<bool> markJobChatMessagesRead(String jobId) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.markJobChatMessagesRead(jobId);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: markJobChatMessagesRead failed: $e');
      return false;
    }
  }

  // Live Location Telemetry
  Future<bool> updateLocation({
    required double latitude,
    required double longitude,
    String? bookingId,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateWorkerLocation(
        latitude: latitude,
        longitude: longitude,
        bookingId: bookingId,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateLocation failed: $e');
      return false;
    }
  }

  // Emergency SOS Safety
  final ValueNotifier<Map<String, dynamic>?> activeSosNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);

  Future<Map<String, dynamic>?> triggerSos({
    double? latitude,
    double? longitude,
    double? accuracy,
    String? bookingId,
    String? reason,
  }) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.triggerSos(
        latitude: latitude,
        longitude: longitude,
        accuracy: accuracy,
        bookingId: bookingId,
        reason: reason,
      );
      final data = res['data'] as Map<String, dynamic>?;
      activeSosNotifier.value = data;
      return data;
    } catch (e) {
      debugPrint('WorkerRepository: triggerSos failed: $e');
      return null;
    }
  }

  Future<bool> resolveSos(String incidentId, {String? resolutionNotes}) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.resolveSos(incidentId, resolutionNotes: resolutionNotes);
      activeSosNotifier.value = null;
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: resolveSos failed: $e');
      return false;
    }
  }
}

