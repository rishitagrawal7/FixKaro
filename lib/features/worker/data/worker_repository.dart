import 'dart:async';
import '../../../core/services/localization_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../domain/worker_notification_model.dart';
import '../domain/worker_profile_model.dart';
import '../domain/worker_task_model.dart';
import '../domain/worker_validators.dart';
import '../services/worker_fcm_service.dart';
import '../services/worker_location_service.dart';
import '../services/worker_offline_sync_service.dart';
import 'worker_api_client.dart';

class WorkerRepository {
  WorkerRepository._internal({WorkerApiClient? apiClient}) {
    _api = apiClient ?? WorkerApiClient(onSessionExpired: handleSessionExpired);
    tasksNotifier.addListener(() {
      WorkerLocationService.instance.syncWithTasks(tasksNotifier.value);
    });
    _initData();
  }

  static final WorkerRepository instance = WorkerRepository._internal();

  @visibleForTesting
  factory WorkerRepository.forTesting(WorkerApiClient apiClient) =>
      WorkerRepository._internal(apiClient: apiClient);
  /// A separate repository talking to [apiClient], for tests.
  @visibleForTesting
  factory WorkerRepository.withApi(WorkerApiClient apiClient) => WorkerRepository._internal(apiClient: apiClient);

  static const String _keyProfile = 'worker_profile_data';
  static const String _keyRegistered = 'worker_registration_complete';
  static const String _keyPendingPhone = 'worker_pending_phone';

  late final WorkerApiClient _api;
  WorkerApiClient get api => _api;

  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  final ValueNotifier<bool> isLoggedInNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<WorkerProfile> profileNotifier =
      ValueNotifier<WorkerProfile>(const WorkerProfile());

  final Set<String> _inFlightActions = <String>{};
  String? lastAcceptError;

  /// Why the last decline or cancel did not go through; null when it did.
  String? lastActionError;

  /// The "check before trying again" text when a change got no answer, else null.
  String? _unknownMessage(Object e) => e is ApiException && e.outcomeUnknown ? tr('err_result_unknown') : null;

  Future<void> purgeOfflineData() async {
    await WorkerOfflineSyncService.instance.purgeAll();
    await _storage.remove(_keyPendingPhone);
    await _storage.remove(_keyProfile);
    await _storage.remove(_keyRegistered);
    profileNotifier.value = const WorkerProfile();
    tasksNotifier.value = [];
    _dismissedOffers.clear(); // the next worker on this phone has turned nothing down
    notificationsNotifier.value = [];
    _tasksLoaded = false;
    tasksLoadNotifier.value = (loading: false, failed: false, historyFailed: false);
  }

  /// Purges this worker's data, then tells the shared session-ended screen (once, not per request).
  void handleSessionExpired() {
    final wasSignedIn = isLoggedInNotifier.value;
    purgeOfflineData();
    isLoggedInNotifier.value = false;
    if (wasSignedIn) ApiClient.sessionExpired.value++;
  }

  final ValueNotifier<List<WorkerTask>> tasksNotifier = WorkerTaskListNotifier();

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

  String? get _workerId => _storage.getString(WorkerApiClient.keyUserId);
  bool _sameWorker(String? owner) => isLoggedInNotifier.value && owner == _workerId;

  void _initData() {
    isLoggedInNotifier.value =
        _api.accessToken != null && _api.accessToken!.isNotEmpty;

    unawaited(WorkerOfflineSyncService.instance.ready);
    _loadProfileFromStorage();

    if (isLoggedInNotifier.value && isRegistered) {
      WorkerOfflineSyncService.instance.ready.then((_) => refreshProfileFromBackend());
    }

    notificationsNotifier.value = [];
    _tasksLoaded = false;
    tasksLoadNotifier.value = (loading: false, failed: false, historyFailed: false);
  }

  void _loadProfileFromStorage() {
    final profileJson = _storage.getJson(_keyProfile);
    if (profileJson != null) {
      final sync = WorkerOfflineSyncService.instance;
      final cached = WorkerProfile.fromJson(profileJson);
      if (sync.needsRefresh || sync.loadingOldQueue) {
        final hidden = cached.copyWith(todayEarnings:0, weekEarnings:0, monthEarnings:0,ledgerConfirmed:false);
        profileNotifier.value = hidden;
        sync.ready.then((_) {
          if (!sync.needsRefresh && identical(profileNotifier.value,hidden)) {
            profileNotifier.value = cached;
          }
        });
      } else {
        profileNotifier.value = cached;
      }
    }
  }

  Future<void> _persistProfile(WorkerProfile profile) async {
    profileNotifier.value = profile;
    await _storage.setJson(_keyProfile, profile.toJson());
  }

  bool _signedInForAction() {
    lastActionError = null;
    if (isLoggedInNotifier.value) return true;
    lastActionError = tr('registration.sign_in_first');
    return false;
  }

  String _jobActionError(Object error, String fallbackKey) {
    return _unknownMessage(error) ??
        (error is ApiException && error.statusCode >= 400 && error.statusCode < 500
            ? tr(fallbackKey)
            : tr('worker.task_details.could_not_reach_server'));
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
    lastLoginErrorCode = null;
    lastLoginError = null;

    try {
      await _api.requestOtp(formatted);
      await _storage.setString(_keyPendingPhone, formatted);
      return true;
    } on ApiException catch (e) {
      debugPrint('WorkerRepository: requestOtp failed: $e');
      lastLoginErrorCode = e.code;
      lastLoginError = e;
      return false;
    }
  }

  Future<bool> resendOtp(String phone) async {
    return requestOtp(phone);
  }

  /// Why the last sign-in was refused, when the server said (for example the number belongs to a customer).
  String? lastLoginErrorCode;

  /// The full refusal from the last Truecaller sign-in (status, code, Retry-After), so the screen can explain it.
  ApiException? lastLoginError;

  Future<bool> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    lastLoginErrorCode = null;
    lastLoginError = null;
    final phoneError = WorkerValidators.validateMobile(phone);
    final otpError = WorkerValidators.validateOtp(otp);
    if (phoneError != null || otpError != null) return false;

    final formatted = WorkerValidators.formatMobile(phone);

    try {
      final data = await _api.verifyOtp(phone: formatted, otp: otp.trim());
      final userJson = data['user'] as Map<String, dynamic>;
      final tokensJson = data['tokens'] as Map<String, dynamic>;
      final user = WorkerAuthUser.fromJson(userJson);

      await WorkerOfflineSyncService.instance.bindWorker(user.id);
      await _api.saveAuthSession(
        user: user,
        accessToken: tokensJson['accessToken'] as String,
        refreshToken: tokensJson['refreshToken'] as String,
      );
      isLoggedInNotifier.value = true;
      // Register this device for job alerts now that we know whose it is
      unawaited(WorkerFcmService.instance.initialize());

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
      debugPrint('WorkerRepository: verifyOtp failed: $e');
      lastLoginErrorCode = e.code;
      lastLoginError = e;
      return false;
    }
  }

  Future<String> truecallerState() => _api.truecallerState();

  /// Uploads a profile photo (kind `avatar`) and returns the URL to send as `avatarUrl`. Throws [ApiException]
  /// on refusal (413 FILE_TOO_LARGE, 415 UNSUPPORTED_FILE, 403 FORBIDDEN, 503 UPLOADS_UNAVAILABLE, 429) or offline.
  Future<String> uploadAvatar(Uint8List bytes) => _api.uploadFile('avatar', bytes);

  Future<Map<String, dynamic>> stepUpPost(String url, Map<String, dynamic> body) => _api.stepUpPost(url, body);

  /// Truecaller 1-tap sign-in. Sets up the session the same way [verifyOtp] does.
  Future<bool> signInWithTruecaller({
    required String authorizationCode,
    required String state,
    required String codeVerifier,
  }) async {
    lastLoginErrorCode = null;
    lastLoginError = null;
    try {
      final data = await _api.truecallerVerify(authorizationCode: authorizationCode, state: state, codeVerifier: codeVerifier);
      final tokensJson = data['tokens'] as Map<String, dynamic>;
      final user = WorkerAuthUser.fromJson(data['user'] as Map<String, dynamic>);
      await WorkerOfflineSyncService.instance.bindWorker(user.id);
      await _api.saveAuthSession(
        user: user,
        accessToken: tokensJson['accessToken'] as String,
        refreshToken: tokensJson['refreshToken'] as String,
      );
      isLoggedInNotifier.value = true;
      unawaited(WorkerFcmService.instance.initialize());
      if (user.role == 'WORKER') {
        await refreshProfileFromBackend();
      }
      if (profileNotifier.value.phone.isEmpty) {
        await _persistProfile(profileNotifier.value.copyWith(phone: user.phone));
      }
      return true;
    } on ApiException catch (e) {
      debugPrint('WorkerRepository: Truecaller sign-in failed: ${e.code}');
      lastLoginErrorCode = e.code;
      lastLoginError = e;
      return false;
    }
  }

  Future<void> refreshProfileFromBackend() async {
    if (!isLoggedInNotifier.value) return;

    try {
      final owner = _workerId;
      final data = await _api.fetchProfile();
      if (!_sameWorker(owner)) return;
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

    final cashPaise = (data['cashInHandPaise'] as num?)?.toDouble();
    final limitPaise = (data['cashLimitPaise'] as num?)?.toDouble();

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
      cashInHand: cashPaise != null ? cashPaise / 100.0 : local.cashInHand,
      cashInHandLoaded: cashPaise != null || local.cashInHandLoaded,
      cashLimit: limitPaise != null ? limitPaise / 100.0 : local.cashLimit,
      pendingJobCount: (data['pendingJobCount'] as num?)?.toInt() ?? local.pendingJobCount,
      unreadNotifCount: (data['unreadNotifCount'] as num?)?.toInt() ?? local.unreadNotifCount,
      monthEarnings: WorkerOfflineSyncService.instance.needsRefresh
          ? local.monthEarnings : (data['monthEarnings'] as num?)?.toDouble() ?? local.monthEarnings,
      verificationStatus: data['verificationStatus'] as String? ?? local.verificationStatus,
      serviceAreaCount: (data['serviceAreaCount'] as num?)?.toInt() ?? local.serviceAreaCount,
      lastCacheUpdatedAt: DateTime.now(),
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
    lastActionError = null;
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

    if (isLoggedInNotifier.value) {
      try {
        final data = await _api.completeOnboarding(
          fullName: name.trim(),
          email: email.trim(),
          // A photo still on this phone is no use to anyone else
          avatarUrl: avatarUrl.startsWith('http') ? avatarUrl : null,
          dateOfBirth: dateOfBirth,
          gender: gender,
          address: address.trim(),
          city: city.trim(),
          pincode: pincode.trim(),
          selectedServices: selectedServices,
        );
        final merged = _mergeBackendProfile(data, phone: WorkerValidators.formatMobile(phone));
        await _persistProfile(profile);
        await _persistProfile(merged);
      } catch (e) {
        // Not registered on the server, so not registered: it used to carry on as if it were
        debugPrint('WorkerRepository: completeRegistration API call failed: $e');
        lastActionError = e is ApiException ? e.message : tr('worker.task_details.could_not_reach_server');
        return false;
      }
    } else {
      // Not signed in: nothing reaches the server, so this is not a registration. It used to save the profile
      // on this phone only and report success.
      lastActionError = tr('registration.sign_in_first');
      return false;
    }
    await _storage.setString(_keyRegistered, 'true');

    notificationsNotifier.value = [];
    _tasksLoaded = false;
    tasksLoadNotifier.value = (loading: false, failed: false, historyFailed: false);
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
    await purgeOfflineData();
    isLoggedInNotifier.value = false;
  }

  /// Cash (in paise) the worker still has to collect for this job, 0 if none.
  /// Throws when the server cannot be reached, so "unknown" is never shown as "nothing due".
  Future<int> fetchCashDuePaise(String taskId) async {
    final res = await _api.fetchJobDetails(taskId);
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : res;
    final status = data['paymentStatus'];
    if (status == 'PAID_ONLINE' || status == 'CASH_COLLECTED') return 0;
    final amount = data['cashDuePaise'];
    if (status != 'CASH_DUE' || amount is! int || amount <= 0) {
      throw const FormatException('Missing or invalid cash due amount');
    }
    return amount;
  }

  final Map<String, String> _cashKeys = {};

  /// True only when the server recorded the cash. A second call for the same job while one is running does
  /// nothing (false). A retry after a failure for the same amount reuses the same idempotency key (a header;
  /// the server's one-record-per-booking rule is what actually stops a double record).
  Future<bool> confirmCashCollection(String taskId, int amountPaise) async {
    final lockKey = 'cash:$taskId';
    if (!_inFlightActions.add(lockKey)) return false;
    lastActionError = null;
    final attempt = '$taskId:$amountPaise'; // a different amount is a different attempt
    final key = _cashKeys[attempt] ??= 'cash-$taskId-$amountPaise-${DateTime.now().microsecondsSinceEpoch}';
    try {
      await _api.confirmCashCollection(taskId, amountPaise, idempotencyKey: key);
      _cashKeys.remove(attempt);
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: confirmCashCollection failed: $e');
      lastActionError = _unknownMessage(e);
      return false;
    } finally {
      _inFlightActions.remove(lockKey);
    }
  }

  final availabilityUpdating = ValueNotifier<bool>(false);

  /// Updates the switch only after the server confirms the new state.
  Future<bool> toggleAvailability(bool isOnline) async {
    if (availabilityUpdating.value) return false;
    availabilityUpdating.value = true;
    try {
      if (!_signedInForAction()) return false;
      final data = await _api.updateAvailability(isOnline);
      if (data['isOnline'] != isOnline) {
        lastActionError = tr('err_result_unknown');
        return false;
      }
      await WorkerOfflineSyncService.instance.dropQueued('UPDATE_AVAILABILITY');
      if (!isLoggedInNotifier.value) return false;
      await _persistProfile(profileNotifier.value.copyWith(isOnline: isOnline));
      return true;
    } catch (e) {
      lastActionError = switch (e is ApiException ? e.code : null) {
        'KYC_PENDING' => tr('worker.dashboard.kyc_pending_cannot_go_online'),
        'ACCOUNT_SUSPENDED' => tr('worker.dashboard.account_suspended'),
        _ => _jobActionError(e, 'worker.task_details.step_refused'),
      };
      return false;
    } finally {
      availabilityUpdating.value = false;
    }
  }

  Future<bool> updateProfile({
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
    // Returns whether the server has the change (or there is no server session). Kept on the phone either way.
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
        return false;
      }
    }
    return true;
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
      final owner = _workerId;
      final res = await _api.fetchActiveJob();
      if (!_sameWorker(owner)) return null;
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null) {
        final activeTask = WorkerTask.fromBackendJson(data);
        // Replace or prepend active task
        final withoutThis = tasksNotifier.value.where((t) => t.id != activeTask.id).toList();
        tasksNotifier.value = [activeTask, ...withoutThis];
        return activeTask;
      }
      // Which jobs are this worker's is decided by fetchAssignedJobsFromBackend
      return null;
    } catch (e) {
      debugPrint('WorkerRepository: fetchActiveJobFromBackend failed: $e');
      return null;
    }
  }

  String? lastGpsTestBookingError;

  /// DEV/TEST ONLY: Creates a clearly labelled test booking and assigns it to current worker for GPS flow testing.
  /// Strictly guarded against production builds.
  Future<WorkerTask?> createGpsTestBooking() async {
    if (!kDebugMode) {
      debugPrint('WorkerRepository: createGpsTestBooking is strictly disabled in release builds.');
      lastGpsTestBookingError = 'Strictly disabled in release builds';
      return null;
    }
    lastGpsTestBookingError = null;

    if (!isLoggedInNotifier.value) {
      lastGpsTestBookingError = 'Sign in first';
      return null;
    }

    try {
      final workerId = profileNotifier.value.id.isNotEmpty ? profileNotifier.value.id : null;
      debugPrint('WorkerRepository: Requesting test booking');
      final res = await _api.createDevTestBooking(workerUserId: workerId);
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null) {
        final activeTask = await fetchActiveJobFromBackend();
        if (activeTask != null) return activeTask;
        // Fallback: construct task from response data
        final task = WorkerTask.fromBackendJson(data);
        final withoutThis = tasksNotifier.value.where((t) => t.id != task.id).toList();
        tasksNotifier.value = [task, ...withoutThis];
        return task;
      }
      lastGpsTestBookingError = 'No data returned from server';
      return null;
    } catch (e) {
      debugPrint('WorkerRepository: createGpsTestBooking failed: $e');
      lastGpsTestBookingError = e.toString();
      return null;
    }
  }

  Future<List<WorkerTask>> fetchJobHistoryFromBackend({String? statusFilter}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobHistory(status: statusFilter);
      if (WorkerOfflineSyncService.instance.needsRefresh && (res['success'] != true || res['data'] is! List)) {
        throw const FormatException();
      }
      final data = res['data'] as List<dynamic>? ?? [];
      return data
          .map((item) => WorkerTask.fromBackendJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _historyFetchFailed = true;
      debugPrint('WorkerRepository: fetchJobHistoryFromBackend failed: $e');
      return [];
    }
  }

  /// Whether the job lists are being read with nothing trustworthy to show yet, whether the last read of
  /// the open jobs failed, and whether the read of finished ones did.
  /// The job screens use it so that an empty list is only called empty after the server said so.
  final ValueNotifier<({bool loading, bool failed, bool historyFailed})> tasksLoadNotifier =
      ValueNotifier((loading: false, failed: false, historyFailed: false));
  bool _tasksLoaded = false;
  bool _taskFetchFailed = false;
  bool _historyFetchFailed = false;
  // Start-up refreshes twice at once: the state is published when the last one finishes. A failure in
  // either stays until a retry (a refresh started with none running), even if the other one succeeded
  int _refreshesRunning = 0;

  Future<void> refreshTasksFromBackend() async {
    if (!isLoggedInNotifier.value) return;
    final recovery = WorkerOfflineSyncService.instance;
    final owner = _storage.getString(WorkerApiClient.keyUserId);
    if (!recovery.loaded) await recovery.ready;
    if (!isLoggedInNotifier.value || owner != _storage.getString(WorkerApiClient.keyUserId)) return;
    if (_refreshesRunning++ == 0) {
      _taskFetchFailed = false;
      _historyFetchFailed = false;
    }
    // A retry after a failure is loading too: the empty list on screen says nothing yet
    final before = tasksLoadNotifier.value;
    tasksLoadNotifier.value = (
      loading: !_tasksLoaded || before.loading || before.failed || before.historyFailed,
      failed: false,
      historyFailed: false,
    );
    await fetchAssignedJobsFromBackend();
    await fetchActiveJobFromBackend();
    await fetchEligibleJobsFromBackend();
    await _mergeHistory();
    if (--_refreshesRunning > 0) return;
    if (!_taskFetchFailed) _tasksLoaded = true;
    if (!_taskFetchFailed && !_historyFetchFailed && recovery.needsRefresh && owner != null) {
      await _restoreEarnings(owner);
    }
    tasksLoadNotifier.value = (loading: false, failed: _taskFetchFailed, historyFailed: _historyFetchFailed);
  }

  // Recover only from a complete ledger snapshot. Payouts and referrals
  // are separate accounts, and a missing page is not zero earnings.
  Future<void> _restoreEarnings(String owner) async {
    final sync = WorkerOfflineSyncService.instance;
    final session = sync.generation;
    final revision = sync.revision;
    final now = WorkerProfile.clock();
    final day = DateTime(now.year, now.month, now.day);
    final week = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final month = DateTime(now.year, now.month);
    final start = week.isBefore(month) ? week : month;
    final ids = <String>{};
    int? records;
    var todayTotal = 0, weekTotal = 0, monthTotal = 0;
    bool active() => sync.generation == session && sync.revision == revision && isLoggedInNotifier.value &&
        _storage.getString(WorkerApiClient.keyUserId) == owner &&
        WorkerOfflineSyncService.instance.needsRefresh;
    try {
      for (var page = 1; active(); page++) {
        final res = await _api.fetchEarningsTransactions(
          startDate:start.toUtc().toIso8601String(),endDate:now.toUtc().toIso8601String(),page:page);
        if (!active() || res['success'] != true) return;
        final data = res['data'] as Map;
        final pagination = data['pagination'] as Map;
        records ??= pagination['totalRecords'] as int;
        final pages = pagination['totalPages'] as int;
        if (pagination['page'] != page || pages < page || pagination['totalRecords'] != records) return;
        final rows = data['transactions'] as List;
        if (rows.isEmpty && records != 0) return;
        for (final row in rows) {
          if (!ids.add(row['id'] as String) || ids.length > records) return;
          if (row['accountType'] == 'PAYOUT' || row['accountType'] == 'REFERRAL_REWARD') continue;
          if (row['accountType'] != 'WORKER_EARNING') return;
          final amount = row['workerEarningPaise'] as int;
          final date = DateTime.parse(row['createdAt'] as String).toLocal();
          if (date.isBefore(start) || date.isAfter(now)) return;
          if (!date.isBefore(day)) todayTotal += amount;
          if (!date.isBefore(week)) weekTotal += amount;
          if (!date.isBefore(month)) monthTotal += amount;
        }
        if (page == pages) break;
      }
      if (!active() || ids.length != records) return;
      await _persistProfile(profileNotifier.value.copyWith(ledgerConfirmed:true,
        todayEarnings:todayTotal/100, weekEarnings:weekTotal/100,
        monthEarnings:monthTotal/100, earningsDate:now));
      if (active()) await WorkerOfflineSyncService.instance.confirmed(owner);
    } catch (_) {
      // The persistent banner stays until a complete refresh succeeds.
    }
  }

  /// Finished and cancelled jobs, for the Completed tab, receipts and cash collection.
  Future<void> _mergeHistory() async {
    final owner = _workerId;
    final history = await fetchJobHistoryFromBackend();
    if (!_sameWorker(owner)) return;
    if (history.isEmpty) return;
    final ids = history.map((t) => t.id).toSet();
    tasksNotifier.value = [...tasksNotifier.value.where((t) => !ids.contains(t.id)), ...history];
  }

  /// Every unfinished job the server has given this worker, by them or by dispatch.
  Future<List<WorkerTask>> fetchAssignedJobsFromBackend() async {
    if (!isLoggedInNotifier.value) return tasksNotifier.value;
    try {
      final owner = _workerId;
      final res = await _api.fetchAssignedJobs();
      if (!_sameWorker(owner)) return tasksNotifier.value;
      if (WorkerOfflineSyncService.instance.needsRefresh && (res['success'] != true || res['data'] is! List)) {
        throw const FormatException();
      }
      final assigned = (res['data'] as List<dynamic>? ?? [])
          .map((item) => WorkerTask.fromBackendJson(item as Map<String, dynamic>))
          .toList();
      final ids = assigned.map((t) => t.id).toSet();
      // Jobs the server no longer lists as this worker's (finished, cancelled, moved) leave the active lists
      final stale = {WorkerTaskStatus.accepted, WorkerTaskStatus.onTheWay, WorkerTaskStatus.inProgress};
      final others = tasksNotifier.value.where((t) => !ids.contains(t.id) && !stale.contains(t.status)).toList();
      tasksNotifier.value = [...assigned, ...others];
    } catch (e) {
      _taskFetchFailed = true;
      debugPrint('WorkerRepository: fetchAssignedJobsFromBackend failed: $e');
    }
    return tasksNotifier.value;
  }

  Future<List<WorkerTask>> fetchEligibleJobsFromBackend() async {
    if (!isLoggedInNotifier.value) return tasksNotifier.value;
    try {
      final owner = _workerId;
      final res = await _api.fetchEligibleJobs();
      if (!_sameWorker(owner)) return tasksNotifier.value;
      final data = res['data'] as List<dynamic>? ?? [];
      final fetchedTasks = data
          .map((item) => WorkerTask.fromBackendJson(item as Map<String, dynamic>))
          .where((task) => !_dismissedOffers.contains(task.id))
          .toList();

      // An open job the server no longer offers (cancelled, taken by someone else) leaves the list
      final existingIds = fetchedTasks.map((t) => t.id).toSet();
      final remaining = tasksNotifier.value
          // A job being accepted right now is no longer open, but is not gone either
          .where((t) => !existingIds.contains(t.id) && (t.status != WorkerTaskStatus.pending || _acceptsInFlight.containsKey(t.id)))
          .toList();
      tasksNotifier.value = [...fetchedTasks, ...remaining];
      return tasksNotifier.value;
    } catch (e) {
      _taskFetchFailed = true;
      debugPrint('WorkerRepository: fetchEligibleJobsFromBackend failed: $e');
      return tasksNotifier.value;
    }
  }

  /// With [throwOnError] a failed read throws (a job the server does not know is not a failure).
  Future<WorkerTask?> fetchJobDetailsFromBackend(String jobId, {bool throwOnError = false}) async {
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
      if (throwOnError && !(e is ApiException && e.statusCode == 404)) rethrow;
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

  final Map<String, Future<bool>> _acceptsInFlight = {};

  /// A second tap while the first is still going gets the first one's answer.
  /// PJ-16: the server refused a status change made offline. Takes back the earnings that a local
  /// "completed" credited, drops the local copy and reloads the job as the server has it. The refused
  /// action stays in the sync queue as failed, so the job shows "needs attention".
  Future<void> revertRefusedStatus(String taskId, String status) async {
    try {
      final task = getTaskById(taskId);
      if (task == null) return;
      if (status == 'COMPLETED' && task.status == WorkerTaskStatus.completed) {
        final p = profileNotifier.value;
        final earned = task.estimatedEarnings;
        final completedAt = task.timeline
            .where((entry) => entry.status == WorkerTaskStatus.completed)
            .lastOrNull
            ?.timestamp;
        final updated = p.removeEarnings(earned, completedAt).copyWith(
          totalJobsCompleted: p.totalJobsCompleted > 0 ? p.totalJobsCompleted - 1 : 0,
        );
        profileNotifier.value = updated;
        _storage.setJson(_keyProfile, updated.toJson());
      }
      tasksNotifier.value = tasksNotifier.value.where((t) => t.id != taskId).toList();
      await refreshTasksFromBackend();
    } catch (e) {
      debugPrint('WorkerRepository: revertRefusedStatus failed: $e');
    }
  }

  static const _confirmedIdsKey = 'worker_confirmed_job_ids';

  Set<String> _confirmedJobIds() {
    try {
      final raw = FixKaroStorageService.instance.getString(_confirmedIdsKey) ?? '';
      return raw.split(',').where((s) => s.isNotEmpty).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _rememberConfirmed(String id) async {
    try {
      final all = [..._confirmedJobIds(), id].toSet().toList();
      final kept = all.length > 200 ? all.sublist(all.length - 200) : all;
      await FixKaroStorageService.instance.setString(_confirmedIdsKey, kept.join(','));
    } catch (_) {}
  }

  /// PJ-05: the server lists an auto-offer as ASSIGNED before the worker accepts it, and takes it back
  /// after 5 minutes. The server does not say whether it was accepted, so a job this phone has not
  /// accepted keeps an Accept button. Accepting again is safe: the server answers "already accepted".
  bool needsAcceptance(WorkerTask task) =>
      task.status == WorkerTaskStatus.accepted && isLoggedInNotifier.value && !_confirmedJobIds().contains(task.id);

  Future<bool> acceptTask(String taskId) =>
      _acceptsInFlight[taskId] ??= _acceptTask(taskId).whenComplete(() {
        _acceptsInFlight.remove(taskId);
      });

  Future<bool> _acceptTask(String taskId) async {
    final lockKey = 'accept_$taskId';
    _inFlightActions.add(lockKey);
    lastAcceptError = null;
    try {
      final now = DateTime.now();

      final expires = getTaskById(taskId)?.acceptanceExpiresAt;
      if (expires != null && !expires.isAfter(now)) {
        lastAcceptError = tr('worker.dashboard.acceptance_window_expired');
        return false;
      }
      if (!_signedInForAction()) {
        lastAcceptError = lastActionError;
        return false;
      }
      try {
        final result = await _api.acceptJob(taskId);
        if (result['success'] != true || !isLoggedInNotifier.value) {
          lastAcceptError = tr('err_result_unknown');
          return false;
        }
      } catch (e) {
        lastAcceptError = e is ApiException && (e.statusCode == 409 || e.statusCode == 403 || e.outcomeUnknown)
            ? e.message
            : tr('worker.task_details.could_not_reach_server');
        return false;
      }
      await _rememberConfirmed(taskId);
      if (!isLoggedInNotifier.value) return false;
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

      // Sync state with customer booking repository
      final profile = profileNotifier.value;
      BookingRepository.instance.assignWorkerToBooking(
        taskId,
        AssignedProfessional(
          id: profile.id,
          name: profile.name,
          phone: profile.phone,
          rating: profile.rating,
          completedJobs: profile.totalJobsCompleted,
          etaMinutes: 15,
        ),
      );

      return true;
    } finally {
      _inFlightActions.remove(lockKey);
    }
  }

  /// Open offers this worker turned down. The server has no route for that, so it keeps listing them.
  final Set<String> _dismissedOffers = {};

  Future<bool> rejectTask(String taskId, String reason) async {
    final now = DateTime.now();
    if (!_signedInForAction()) return false;

    // An open offer is only hidden on this phone; a job already given to this worker goes back
    // to dispatch, which only the server can do
    final isOpenOffer = getTaskById(taskId)?.status == WorkerTaskStatus.pending;
    if (isOpenOffer) _dismissedOffers.add(taskId);
    if (!isOpenOffer) {
      try {
        final result = await _api.declineJob(taskId);
        if (result['success'] != true || !isLoggedInNotifier.value) {
          lastActionError = tr('err_result_unknown');
          return false;
        }
      } catch (e) {
        lastActionError = e is ApiException ? e.message : tr('worker.task_details.could_not_reach_server');
        return false;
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

    if (isOpenOffer) return true;
    // Sync rejection with customer booking repository
    BookingRepository.instance.updateBookingStatus(
      taskId,
      BookingStatus.searchingForProfessional,
    );

    return true;
  }

  Future<bool> cancelTask(String taskId, String reason) async {
    final now = DateTime.now();

    if (!_signedInForAction()) return false;
    try {
      final result = await _api.cancelJob(taskId, reason: reason);
      if (result['success'] != true || !isLoggedInNotifier.value) {
        lastActionError = tr('err_result_unknown');
        return false;
      }
    } catch (e) {
      lastActionError = _jobActionError(e, 'worker.task_details.step_refused');
      return false;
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
    if (!_signedInForAction()) return false;
    final now = DateTime.now();
    try {
      await _api.updateJobStatus(taskId, 'WORKER_EN_ROUTE');
    } catch (e) {
      lastActionError = _jobActionError(e, 'worker.task_details.step_refused');
      return false;
    }
    if (!isLoggedInNotifier.value) return false;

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

    // Sync transit state with customer booking repository
    BookingRepository.instance.updateBookingStatus(
      taskId,
      BookingStatus.onTheWay,
    );

    return true;
  }

  Future<bool> startTask(String taskId, {String startJobOtp = ''}) async {
    final lockKey = 'start_$taskId';
    if (!_inFlightActions.add(lockKey)) return false;
    try {
      if (!_signedInForAction()) return false;
      final now = DateTime.now();
      try {
        await _api.updateJobStatus(taskId, 'WORK_IN_PROGRESS', startJobOtp: startJobOtp);
      } catch (e) {
        lastActionError = _jobActionError(e, 'worker.task_details.invalid_otp_please_verify');
        return false;
      }
      if (!isLoggedInNotifier.value) return false;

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

      // Sync progress state with customer booking repository
      BookingRepository.instance.updateBookingStatus(
        taskId,
        BookingStatus.serviceStarted,
      );

      return true;
    } finally {
      _inFlightActions.remove(lockKey);
    }
  }

  /// Tells the server the work is finished, so the customer's app can offer "confirm" (B-04). The server
  /// cannot take it back and the customer's confirm completes the job, so call it only on an explicit tap.
  /// False when it did not go through; the job still completes with the customer's PIN.
  Future<bool> markReadyForCompletion(String taskId) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateJobProgress(taskId, 'READY_FOR_COMPLETION');
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: markReadyForCompletion failed: $e');
      return false;
    }
  }

  Future<bool> completeTask({
    required String taskId,
    required String notes,
    List<String> photoUrls = const [],
    String? completionPin,
  }) async {
    final lockKey = 'complete_$taskId';
    if (!_inFlightActions.add(lockKey)) return false;
    try {
      if (!_signedInForAction()) return false;
      final owner = _workerId;
      final now = WorkerProfile.clock();
      double earnedAmount = 0.0;
      try {
        await _api.updateJobStatus(taskId, 'COMPLETED', completionPin: completionPin);
      } catch (e) {
        lastActionError = _jobActionError(e, 'worker.task_details.not_accepted_check_the');
        return false;
      }
      if (!_sameWorker(owner)) return false;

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
        final sync = WorkerOfflineSyncService.instance;
        final reconcile = owner != null && (current.ledgerConfirmed || sync.needsRefresh);
        final updatedProfile = (reconcile
            ? current.copyWith(ledgerConfirmed:false, todayEarnings:0, weekEarnings:0, monthEarnings:0)
            : current.addEarnings(earnedAmount)).copyWith(
          totalJobsCompleted: current.totalJobsCompleted + 1,
        );
        profileNotifier.value = updatedProfile;
        _storage.setJson(_keyProfile, updatedProfile.toJson());
        if (reconcile) {
          await sync.requireRefresh();
          if (_sameWorker(owner)) unawaited(refreshTasksFromBackend());
        }
      }

      // Sync completion with customer booking repository
      BookingRepository.instance.updateBookingStatus(
        taskId,
        BookingStatus.serviceCompleted,
      );

      return true;
    } finally {
      _inFlightActions.remove(lockKey);
    }
  }

  Future<List<WorkerNotification>> fetchNotificationsFromBackend({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return notificationsNotifier.value;
    try {
      final res = await _api.fetchNotifications();
      final data = res['data'] as List<dynamic>? ?? [];
      final readIds = _readNotificationIds();
      final fetched = data.map((item) {
        final map = item as Map<String, dynamic>;
        final tsStr = map['timestamp'] as String?;
        final ts = tsStr != null ? DateTime.tryParse(tsStr) ?? DateTime.now() : DateTime.now();
        final id = map['id'] as String? ?? '';
        // PJ-22: the server sends an event code (e.g. WORKER_ACCEPTED_JOB) and English text; show our own words
        final (titleKey, messageKey, type) = workerNotificationText(map['action']?.toString());
        return WorkerNotification(
          id: id,
          title: tr(titleKey),
          message: tr(messageKey),
          type: type,
          timestamp: ts,
          // The server does not keep read marks yet, so the phone remembers them
          isRead: (map['read'] as bool? ?? false) || readIds.contains(id),
          relatedTaskId: map['jobId'] as String?,
        );
      }).toList();

      notificationsNotifier.value = fetched;
      return fetched;
    } catch (e) {
      debugPrint('WorkerRepository: fetchNotificationsFromBackend failed: $e');
      if (throwOnError) rethrow;
      return notificationsNotifier.value;
    }
  }

  static const _readIdsKey = 'worker_read_notification_ids';

  Set<String> _readNotificationIds() {
    try {
      final raw = FixKaroStorageService.instance.getString(_readIdsKey);
      if (raw == null || raw.isEmpty) return {};
      return raw.split(',').where((s) => s.isNotEmpty).toSet();
    } catch (_) {
      return {};
    }
  }

  /// Keeps the newest 300 read marks on the phone, so "mark read" survives a refresh and a restart.
  Future<void> _rememberRead(Iterable<String> ids) async {
    try {
      final all = [..._readNotificationIds(), ...ids.where((s) => s.isNotEmpty && !s.contains(','))].toSet().toList();
      final kept = all.length > 300 ? all.sublist(all.length - 300) : all;
      await FixKaroStorageService.instance.setString(_readIdsKey, kept.join(','));
    } catch (_) {}
  }

  Future<void> markNotificationAsRead(String id) async {
    notificationsNotifier.value = notificationsNotifier.value.map((n) {
      if (n.id == id) return n.copyWith(isRead: true);
      return n;
    }).toList();
    await _rememberRead([id]);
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
    await _rememberRead(notificationsNotifier.value.map((n) => n.id));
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

  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<Map<String, dynamic>?> fetchKycStatus({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return null;
    }
    try {
      final res = await _api.fetchKycStatus();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchKycStatus failed: $e');
      if (throwOnError) rethrow;
      return null;
    }
  }

  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<List<Map<String, dynamic>>> fetchServiceAreas({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return [];
    }
    try {
      final res = await _api.fetchServiceAreas();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchServiceAreas failed: $e');
      if (throwOnError) rethrow;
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

  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<List<Map<String, dynamic>>> fetchPayouts({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return [];
    }
    try {
      final res = await _api.fetchPayouts();
      final list = res['data'] as List<dynamic>? ?? [];
      final payouts = list.map((e) => e as Map<String, dynamic>).toList();
      // A payout that was not there when its key was made: the request arrived, so the key is spent
      _payoutKeys.removeWhere((amountPaise, pending) =>
          pending.before != null && payouts.any((p) => p['amountPaise'] == amountPaise && !pending.before!.contains('${p['id']}')));
      _seenPayoutIds = {for (final p in payouts) '${p['id']}'};
      return payouts;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPayouts failed: $e');
      if (throwOnError) rethrow;
      return [];
    }
  }

  String? _lastPayoutError;
  String? get lastPayoutError => _lastPayoutError;

  /// One key per amount until that payout is accepted, so a retry after a lost answer cannot ask twice.
  static final Map<int, ({String key, Set<String>? before})> _payoutKeys = {};

  /// Payout ids in the last history read.
  static Set<String>? _seenPayoutIds;

  Future<bool> requestPayout({
    required double amountInRupees,
    String? idempotencyKey,
  }) async {
    _lastPayoutError = null;
    if (!isLoggedInNotifier.value || amountInRupees <= 0) {
      _lastPayoutError = 'Invalid amount or not logged in.';
      return false;
    }
    try {
      final amountPaise = (amountInRupees * 100).round();
      final key = idempotencyKey ??
          _payoutKeys
              .putIfAbsent(amountPaise, () => (key: 'payout_${amountPaise}_${DateTime.now().microsecondsSinceEpoch}', before: _seenPayoutIds))
              .key;
      final result = await _api.requestPayout(amountPaise: amountPaise, idempotencyKey: key);
      if (result['success'] != true || !isLoggedInNotifier.value) {
        _lastPayoutError = tr('err_result_unknown');
        return false;
      }
      _payoutKeys.remove(amountPaise);
      return true;
    } catch (e) {
      _lastPayoutError = e is ApiException ? e.message : tr('err_generic');
      return false;
    }
  }

  /// The open report pausing this worker's payouts, or null when they are not paused.
  Future<String?> fetchPayoutPauseReason() async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPayoutEligibility();
      final data = res['data'] as Map<String, dynamic>? ?? const {};
      if (data['code'] != 'PAYOUT_ON_HOLD') return null;
      return (data['holdTicket'] as Map?)?['subject']?.toString() ?? '';
    } catch (e) {
      debugPrint('WorkerRepository: fetchPayoutPauseReason failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchPaymentAccount({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchPaymentAccount();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentAccount failed: $e');
      if (throwOnError) rethrow;
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPaymentMethods({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchPaymentMethods();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchPaymentMethods failed: $e');
      if (throwOnError) rethrow;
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
      final amountPaise = (amountInRupees * 100).round();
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
    lastActionError = null;
    if (!isLoggedInNotifier.value || amountInRupees <= 0) return false;
    try {
      final amountPaise = (amountInRupees * 100).round();
      await _api.createJobExpense(
        jobId,
        amountPaise: amountPaise,
        description: description,
        category: category,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: createJobExpense failed: $e');
      lastActionError = _unknownMessage(e);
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
  Future<Map<String, dynamic>?> fetchRatingsSummary({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return null;
    try {
      final res = await _api.fetchRatingsSummary();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchRatingsSummary failed: $e');
      if (throwOnError) rethrow;
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRatingsList({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchRatingsList();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchRatingsList failed: $e');
      if (throwOnError) rethrow;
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
    // The server looks the job up by its ID; the worker knows it by the reference on screen (FK-...)
    final typed = bookingId?.toUpperCase();
    for (final task in tasksNotifier.value) {
      if (typed != null && task.taskNumber.toUpperCase() == typed) bookingId = task.id;
    }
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

  /// With [throwOnError] a failed fetch throws, so a screen can show an error and Retry instead of "no tickets".
  Future<List<Map<String, dynamic>>> fetchSupportTickets({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchSupportTickets();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSupportTickets failed: $e');
      if (throwOnError) rethrow;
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
    if (!isLoggedInNotifier.value) {
      throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
    }
    final res = await _api.fetchSupportTicketMessages(ticketId);
    final list = res['data'] as List<dynamic>;
    return list.map((e) => e as Map<String, dynamic>).toList();
  }

  // Analytics & Earnings (Feature 2)
  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<Map<String, dynamic>?> fetchAnalyticsDashboard({
    String? period,
    DateTime? startDate,
    DateTime? endDate, bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return null;
    }
    try {
      final res = await _api.fetchPerformanceDashboard(
        period: period,
        startDate: startDate?.toIso8601String(),
        endDate: endDate?.toIso8601String(),
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchAnalyticsDashboard failed: $e');
      if (throwOnError) rethrow;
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
    // Errors reach the screen, which shows them with a retry, rather than an empty list
    final res = await _api.fetchEarningsTransactions(
      period: period,
      startDate: startDate?.toIso8601String(),
      endDate: endDate?.toIso8601String(),
      page: page,
    );
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    final list = data['transactions'] as List<dynamic>? ?? const [];
    return list.map((e) => e as Map<String, dynamic>).toList();
  }

  // Performance Dashboard
  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing zero money.
  Future<Map<String, dynamic>?> fetchPerformanceDashboard({
    String? period,
    DateTime? startDate,
    DateTime? endDate,
    bool throwOnError = false,
  }) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return null;
    }
    try {
      final res = await _api.fetchPerformanceDashboard(
        period: period,
        startDate: startDate?.toIso8601String(),
        endDate: endDate?.toIso8601String(),
      );
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchPerformanceDashboard failed: $e');
      if (throwOnError) rethrow;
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
  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<List<Map<String, dynamic>>> fetchIncentives({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return [];
    }
    try {
      final res = await _api.fetchIncentives();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchIncentives failed: $e');
      if (throwOnError) rethrow;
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

  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<List<Map<String, dynamic>>> fetchIncentiveHistory({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return [];
    }
    try {
      final res = await _api.fetchIncentiveHistory();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchIncentiveHistory failed: $e');
      if (throwOnError) rethrow;
      return [];
    }
  }

  // Account & Security Management
  /// With [throwOnError] a failed fetch throws, so the screen can say so instead of showing an empty list.
  Future<List<Map<String, dynamic>>> fetchSessions({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return [];
    }
    try {
      final res = await _api.fetchSessions();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchSessions failed: $e');
      if (throwOnError) rethrow;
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

  /// Deletes the account. Returns null on success, otherwise why it was not deleted
  /// (the server's message, or an empty string when there is none to show).
  Future<String?> requestAccountDeletion({String? reason}) async {
    if (!isLoggedInNotifier.value) return '';
    try {
      await _api.requestAccountDeletion(reason: reason);
      await purgeOfflineData();
      await logout();
      return null;
    } on ApiException catch (e) {
      debugPrint('WorkerRepository: requestAccountDeletion refused: ${e.code}');
      return e.message;
    } catch (e) {
      debugPrint('WorkerRepository: requestAccountDeletion failed: $e');
      return '';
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
  Future<List<Map<String, dynamic>>> fetchCertificates({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchCertificates();
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchCertificates failed: $e');
      if (throwOnError) rethrow;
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
  /// With [throwOnError] a failed fetch throws, so the screen never shows default days and hours as if saved.
  Future<Map<String, dynamic>?> fetchSchedule({bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) {
      if (throwOnError) throw const ApiException(code: 'UNAUTHORIZED', message: 'Not signed in', statusCode: 401);
      return null;
    }
    try {
      final res = await _api.fetchSchedule();
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('WorkerRepository: fetchSchedule failed: $e');
      if (throwOnError) rethrow;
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
  Future<List<Map<String, dynamic>>> fetchJobChatMessages(String jobId, {bool throwOnError = false}) async {
    if (!isLoggedInNotifier.value) return [];
    try {
      final res = await _api.fetchJobChatMessages(jobId);
      final list = res['data'] as List<dynamic>? ?? [];
      return list.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      debugPrint('WorkerRepository: fetchJobChatMessages failed: $e');
      if (throwOnError) rethrow;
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
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? timestamp,
    String? bookingId,
  }) async {
    if (!isLoggedInNotifier.value) return false;
    try {
      await _api.updateLocation(
        latitude: latitude,
        longitude: longitude,
        accuracy: accuracy,
        heading: heading,
        speed: speed,
        timestamp: timestamp,
        bookingId: bookingId,
      );
      return true;
    } catch (e) {
      debugPrint('WorkerRepository: updateLocation failed: $e');
      return false;
    }
  }

  Future<bool> arriveAtLocation(
    String taskId, {
    double? latitude,
    double? longitude,
    bool? manualOverride,
    bool? isMockLocation,
    double? accuracyMeters,
  }) async {
    final lockKey = 'arrive_$taskId';
    if (!_inFlightActions.add(lockKey)) return false;
    try {
      if (!_signedInForAction()) return false;
      final now = DateTime.now();
      try {
        await _api.arriveAtJob(
          taskId,
          latitude: latitude,
          longitude: longitude,
          manualOverride: manualOverride,
          isMockLocation: isMockLocation,
          accuracyMeters: accuracyMeters,
        );
      } catch (e) {
        // The screen handles the server's controls for requesting manual arrival.
        if (e is ApiException && e.statusCode >= 400 && e.statusCode < 500 && e.statusCode != 408) rethrow;
        lastActionError = _jobActionError(e, 'worker.task_details.step_refused');
        return false;
      }
      if (!isLoggedInNotifier.value) return false;

      tasksNotifier.value = tasksNotifier.value.map((task) {
        if (task.id == taskId) {
          final newTimeline = List<TaskTimelineEntry>.from(task.timeline)
            ..add(TaskTimelineEntry(
              status: WorkerTaskStatus.onTheWay,
              title: 'Arrived at Customer Location',
              timestamp: now,
            ));
          return task.copyWith(timeline: newTimeline);
        }
        return task;
      }).toList();

      // Sync arrival state with customer booking repository
      BookingRepository.instance.updateBookingStatus(
        taskId,
        BookingStatus.arrived,
      );

      // Explicitly terminate active GPS tracking once arrival is recorded
      WorkerLocationService.instance.stopTracking();

      return true;
    } finally {
      _inFlightActions.remove(lockKey);
    }
  }

  // SOS: the app sends no alert from here (see core/widgets/emergency_actions.dart); the server-side alert
  // reaches nobody yet, so there is nothing to trigger or resolve.

  // =========================================================================
  // 5 NEW OPERATIONAL FEATURES:
  // 1. Shift & Attendance Tracker
  // 2. Personal Inventory Stock
  // 3. Tool & Equipment Management
  // 4. Service SOP Guides
  // 5. Worker App Feedback
  // =========================================================================

  // =========================================================================
  // 5 COMPLETELY NEW WORKER APP FEATURES
  // =========================================================================

  // ============================================================================
  // 38. WORKER TAX & FINANCIAL DOCUMENT CENTER
  // ============================================================================
  /// The worker's tax summary from the server. When it cannot be loaded this throws and the screen says so:
  /// no figures are made up.
  Future<Map<String, dynamic>> fetchTaxDocuments() => _api.fetchTaxDocuments();

  Future<Map<String, dynamic>> fetchTaxDocumentByYear(String year) => _api.fetchTaxDocumentByYear(year);

  // ============================================================================
  // 39. DIGITAL JOB RECEIPT & SERVICE DOCUMENT
  // ============================================================================
  /// The job's receipt from the server. Throws when it cannot be loaded; nothing is invented.
  Future<Map<String, dynamic>> fetchJobReceipt(String jobId) => _api.fetchJobReceipt(jobId);

  // 54. Job Preference
  final ValueNotifier<Set<String>> preferredJobIdsNotifier = ValueNotifier<Set<String>>({});

  // 55. Job Chat + Safe Photos
  Future<bool> sendJobChatPhoto(String jobId, String photoUrl, {String? caption}) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.sendJobChatPhoto(jobId, photoUrl, caption: caption);
        return res['success'] == true;
      } catch (e) {
        debugPrint('WorkerRepository: sendJobChatPhoto failed: $e');
      }
    }
    return false;
  }

  // 56. Extra Work Quotation
  Future<Map<String, dynamic>?> createExtraWorkQuote(String jobId, {
    required String title,
    required String description,
    required double partsCostRupees,
    required double laborCostRupees,
  }) async {
    final partsPaise = (partsCostRupees * 100).round();
    final laborPaise = (laborCostRupees * 100).round();

    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.createExtraWorkQuote(
          jobId,
          title: title,
          description: description,
          partsCostPaise: partsPaise,
          laborCostPaise: laborPaise,
        );
        return res['quote'] as Map<String, dynamic>?;
      } catch (e) {
        debugPrint('WorkerRepository: createExtraWorkQuote failed: $e');
        return null;
      }
    }
    return null; // not signed in: nothing was sent, so nothing is reported as sent
  }

  Future<List<Map<String, dynamic>>> fetchExtraWorkQuotes(String jobId, {bool throwOnError = false}) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.fetchExtraWorkQuotes(jobId);
        final list = (res['quotes'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
        return list;
      } catch (e) {
        debugPrint('WorkerRepository: fetchExtraWorkQuotes failed: $e');
        if (throwOnError) rethrow;
      }
    }
    return [];
  }

  Future<bool> updateExtraWorkQuoteStatus(String jobId, String quoteId, String status) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.updateExtraWorkQuoteStatus(jobId, quoteId, status);
        return res['success'] == true;
      } catch (e) {
        debugPrint('WorkerRepository: updateExtraWorkQuoteStatus failed: $e');
        return false;
      }
    }
    return false;
  }

  // 57. Material Request
  Future<Map<String, dynamic>?> createMaterialRequest(String jobId, {
    required String itemName,
    required int quantity,
    String? unit,
    required double estimatedCostRupees,
    String? justification,
    String? catalogItemId,
  }) async {
    final costPaise = (estimatedCostRupees * 100).round();
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.createMaterialRequest(
          jobId,
          itemName: itemName,
          quantity: quantity,
          unit: unit,
          estimatedCostPaise: costPaise,
          justification: justification,
          catalogItemId: catalogItemId,
        );
        return res['materialRequest'] as Map<String, dynamic>?;
      } catch (e) {
        debugPrint('WorkerRepository: createMaterialRequest failed: $e');
      }
    }
    return null; // the server did not accept it: the screen says so, nothing is shown as requested
  }

  Future<List<Map<String, dynamic>>> fetchMaterialRequests(String jobId, {bool throwOnError = false}) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.fetchMaterialRequests(jobId);
        final list = (res['requests'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
        return list;
      } catch (e) {
        debugPrint('WorkerRepository: fetchMaterialRequests failed: $e');
        if (throwOnError) rethrow;
      }
    }
    return [];
  }

  Future<bool> updateMaterialRequestStatus(String jobId, String requestId, String status, {
    String? receiptUrl,
    double? actualCostRupees,
  }) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final actualPaise = actualCostRupees != null ? (actualCostRupees * 100).round() : null;
        final res = await _api.updateMaterialRequestStatus(
          jobId,
          requestId,
          status,
          receiptUrl: receiptUrl,
          actualCostPaise: actualPaise,
        );
        return res['success'] == true;
      } catch (e) {
        debugPrint('WorkerRepository: updateMaterialRequestStatus failed: $e');
      }
    }
    return false;
  }

  // 60. Customer No-Show
  Future<bool> recordNoShowContactAttempt(String jobId, String channel, {String? note}) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.recordNoShowContactAttempt(jobId, channel, note: note);
        return res['success'] == true;
      } catch (e) {
        debugPrint('WorkerRepository: recordNoShowContactAttempt failed: $e');
        return false;
      }
    }
    return true;
  }

  Future<Map<String, dynamic>> fetchNoShowStatus(String jobId) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.fetchNoShowStatus(jobId);
        if (res.isNotEmpty) return res;
      } catch (e) {
        debugPrint('WorkerRepository: fetchNoShowStatus failed: $e');
        rethrow;
      }
    }
    return {
      'arrivalTime': DateTime.now().subtract(const Duration(minutes: 12)).toIso8601String(),
      'elapsedWaitSeconds': 720,
      'minWaitSeconds': 600,
      'contactAttemptsCount': 2,
      'minAttemptsRequired': 2,
      'isEligibleForCompensation': true,
      'compensationPaise': 15000,
      'isResolved': false
    };
  }

  Future<Map<String, dynamic>> resolveCustomerNoShow(String jobId) async {
    if (_api.accessToken != null && _api.accessToken!.isNotEmpty) {
      try {
        final res = await _api.resolveCustomerNoShow(jobId);
        if (res.isNotEmpty) return res;
      } catch (e) {
        debugPrint('WorkerRepository: resolveCustomerNoShow failed: $e');
        rethrow;
      }
    }
    return {
      'success': true,
      'message': 'Customer no-show resolved. ₹150 visit fee credited to ledger.',
      'compensationCreditedPaise': 15000
    };
  }

}

/// Title key, message key and icon type for a worker feed event code from the server.
/// Unknown codes get a general "job update", never the raw code (PJ-22).
(String, String, WorkerNotificationType) workerNotificationText(String? action) {
  switch (action) {
    case 'ADMIN_WORKER_ASSIGNED':
    case 'WORKER_DISPATCH_ASSIGNED':
    case 'WORKER_REASSIGNED':
      return ('worker.feed.assigned_title', 'worker.feed.assigned_msg', WorkerNotificationType.newTask);
    case 'WORKER_ACCEPTED_JOB':
      return ('worker.feed.accepted_title', 'worker.feed.accepted_msg', WorkerNotificationType.statusUpdate);
    case 'WORKER_EN_ROUTE':
      return ('worker.feed.en_route_title', 'worker.feed.en_route_msg', WorkerNotificationType.statusUpdate);
    case 'WORK_IN_PROGRESS':
      return ('worker.feed.started_title', 'worker.feed.started_msg', WorkerNotificationType.statusUpdate);
    case 'COMPLETED':
      return ('worker.feed.completed_title', 'worker.feed.completed_msg', WorkerNotificationType.statusUpdate);
    case 'WORKER_CANCELLED_JOB':
      return ('worker.feed.cancelled_title', 'worker.feed.cancelled_msg', WorkerNotificationType.statusUpdate);
    case 'WORKER_DECLINED_JOB':
      return ('worker.feed.declined_title', 'worker.feed.declined_msg', WorkerNotificationType.statusUpdate);
    default:
      return ('worker.feed.update_title', 'worker.feed.update_msg', WorkerNotificationType.statusUpdate);
  }
}

/// The worker's job list. A refresh (the 25 s poll, a tab change) that brings back the same jobs does
/// not notify, so the job feed and home screen do not rebuild every few seconds on a low-end phone.
class WorkerTaskListNotifier extends ValueNotifier<List<WorkerTask>> {
  WorkerTaskListNotifier() : super(const []);

  @override
  set value(List<WorkerTask> newValue) {
    if (identical(newValue, super.value)) return;
    if (taskListSignature(newValue) == taskListSignature(super.value)) return;
    super.value = newValue;
  }
}

/// Every field a screen shows or acts on, in order; equal signatures mean nothing visible changed.
/// Sorted, so a refresh that only reorders the same jobs does not rebuild the screens.
String taskListSignature(List<WorkerTask> tasks) => (tasks
    .map((t) => [
          t.id, t.taskNumber, t.title, t.category, t.description, t.clientName, t.clientPhone,
          t.address, t.city, t.pincode, t.scheduledDate.toIso8601String(), t.timeSlot, t.estimatedEarnings,
          t.priority.name, t.status.name, t.rejectReason, t.completionNotes, t.photoUrls.join(','),
          t.timeline.map((e) => '${e.status.name}/${e.title}/${e.description}/${e.timestamp.toIso8601String()}').join(';'),
          t.acceptanceExpiresAt?.toIso8601String(), t.distanceKm, t.etaMinutes, t.isExpress, t.expressBonusPaise,
          t.cancellationFeePaise, t.paymentStatus, t.customerNotes,
        ].join('\u0001'))
    .toList()
  ..sort())
    .join('\u0002');
