import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/storage_service.dart';

enum AdminRole { admin, staff, superAdmin }

@visibleForTesting
Map<String, dynamic>? decodeAdminTodaySummary(dynamic response) {
  if (response is! Map<String, dynamic>) return null;
  final data = response['data'];
  if (data is Map) return Map<String, dynamic>.from(data);
  return response;
}

/// Represents the server-authoritative admin context returned by GET /api/v1/admin/me.
/// Populated after a successful login when the user's role is ADMIN or STAFF.
class AdminContext {
  final String role;
  final bool isAdmin;
  final bool isSuperAdmin;
  final List<String> permissions;
  final String? name;
  final String? fullName;

  const AdminContext({
    required this.role,
    required this.isAdmin,
    required this.isSuperAdmin,
    required this.permissions,
    this.name,
    this.fullName,
  });

  /// Returns true if this context grants the given permission code.
  /// ADMIN/SuperAdmin implicitly has all permissions.
  bool canDo(String permissionCode) {
    if (isSuperAdmin || isAdmin) return true;
    return permissions.contains(permissionCode);
  }

  factory AdminContext.fromJson(Map<String, dynamic> json) {
    return AdminContext(
      role: json['role']?.toString() ?? 'STAFF',
      isAdmin: json['isAdmin'] as bool? ?? false,
      isSuperAdmin: json['isSuperAdmin'] as bool? ?? false,
      name: json['name']?.toString() ?? json['fullName']?.toString(),
      fullName: json['fullName']?.toString() ?? json['name']?.toString(),
      permissions: (json['permissions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }
}

class AdminUser {
  final String id;
  final String phone;
  final String email;
  final String name;
  final String role; // 'ADMIN' or 'STAFF'
  final String? token;

  const AdminUser({
    required this.id,
    this.phone = '',
    required this.email,
    required this.name,
    required this.role,
    this.token,
  });

  bool get isAdmin =>
      role.toUpperCase() == 'ADMIN' ||
      role.toUpperCase() == 'SUPERADMIN' ||
      role.toUpperCase() == 'SUPER_ADMIN';
  bool get isSuperAdmin =>
      role.toUpperCase() == 'SUPERADMIN' ||
      role.toUpperCase() == 'SUPER_ADMIN';
  bool get isStaff => role.toUpperCase() == 'STAFF';
  bool get isOps => role.toUpperCase() == 'OPS';
  bool get isFinance => role.toUpperCase() == 'FINANCE';
  bool get hasAdminAccess => isAdmin || isStaff || isOps || isFinance;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      name:
          json['name']?.toString() ??
          json['fullName']?.toString() ??
          json['email']?.toString() ??
          'Administrator',
      role: json['role']?.toString() ?? 'ADMIN',
      token: json['token']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'phone': phone,
    'email': email,
    'name': name,
    'role': role,
    if (token != null) 'token': token,
  };
}

class AdminRepository {
  AdminRepository._internal();
  static final AdminRepository instance = AdminRepository._internal();
  factory AdminRepository() => instance;

  final ValueNotifier<AdminUser?> currentAdminNotifier =
      ValueNotifier<AdminUser?>(null);
  final ValueNotifier<bool> isAuthenticatedNotifier = ValueNotifier<bool>(
    false,
  );

  /// Server-authoritative admin context; populated via [fetchMyAdminContext].
  /// Null means the user is not an admin or the context has not been loaded yet.
  final ValueNotifier<AdminContext?> adminContextNotifier =
      ValueNotifier<AdminContext?>(null);

  bool get isAuthenticated =>
      isAuthenticatedNotifier.value && currentAdminNotifier.value != null;
  bool get hasAdminPrivileges =>
      currentAdminNotifier.value?.hasAdminAccess ?? false;

  Future<void> restoreSession() async {
    // If a valid admin is already in memory, keep it.
    final existingUser = currentAdminNotifier.value;
    if (existingUser != null && existingUser.hasAdminAccess) {
      isAuthenticatedNotifier.value = true;
      return;
    }

    // Try to restore from persisted token/user data.
    final storedUser = FixKaroStorageService.instance.getJson(
      FixKaroStorageService.keyUserData,
    );
    final storedToken = FixKaroStorageService.instance.getAccessToken();

    if (storedUser != null && storedToken != null && storedToken.isNotEmpty) {
      final user = AdminUser.fromJson({
        ...storedUser,
        'token': storedToken,
      });
      if (user.hasAdminAccess) {
        currentAdminNotifier.value = user;
        isAuthenticatedNotifier.value = true;
        fetchMyAdminContext();
        return;
      }
    }

    currentAdminNotifier.value = null;
    isAuthenticatedNotifier.value = false;
  }

  /// Step 1: Request OTP for Admin phone number
  Future<bool> requestOtp(String phone) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.requestOtp,
        body: {'phone': phone.trim()},
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: requestOtp failed: $e');
      return false;
    }
  }

  /// Step 2: Verify OTP, store server JWT tokens, and validate ADMIN / STAFF role
  Future<bool> verifyOtp({required String phone, required String otp}) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.verifyOtp,
        body: {'phone': phone.trim(), 'otp': otp.trim()},
      );

      final payload = res is Map<String, dynamic>
          ? res
          : <String, dynamic>{};

      final nestedData = payload['data'] is Map
          ? Map<String, dynamic>.from(payload['data'] as Map)
          : <String, dynamic>{};

      final userJson = payload['user'] is Map
          ? Map<String, dynamic>.from(payload['user'] as Map)
          : (nestedData['user'] is Map
              ? Map<String, dynamic>.from(nestedData['user'] as Map)
              : <String, dynamic>{});

      final tokensJson = payload['tokens'] is Map
          ? Map<String, dynamic>.from(payload['tokens'] as Map)
          : (nestedData['tokens'] is Map
              ? Map<String, dynamic>.from(nestedData['tokens'] as Map)
              : <String, dynamic>{});

      final accessToken = tokensJson['accessToken']?.toString() ?? '';
      final refreshToken = tokensJson['refreshToken']?.toString() ?? '';

      final user = AdminUser.fromJson({
        ...userJson,
        'token': accessToken,
      });

      if (accessToken.isNotEmpty) {
        await FixKaroStorageService.instance.saveAuthTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
        );
        await FixKaroStorageService.instance.setJson(
          FixKaroStorageService.keyUserData,
          {
            ...userJson,
            'role': user.role,
            'token': accessToken,
          },
        );
      }

      currentAdminNotifier.value = user;
      isAuthenticatedNotifier.value = user.hasAdminAccess;

      if (user.hasAdminAccess) {
        return true;
      }

      debugPrint(
        'AdminRepository: login rejected: insufficient administrative role: ${user.role}',
      );
      await FixKaroStorageService.instance.clearAuthSession();
    } catch (e) {
      debugPrint('AdminRepository: verifyOtp failed: $e');
    }
    return false;
  }

  /// Conventional Secure Admin Login via Email/Username/Phone + Password
  Future<bool> loginWithPassword({
    required String identifier,
    required String password,
    String? totpCode,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.adminLogin,
        body: {
          'identifier': identifier.trim(),
          'password': password,
          if (totpCode != null && totpCode.isNotEmpty) 'totpCode': totpCode,
        },
      );

      final payload = res is Map<String, dynamic> ? res : <String, dynamic>{};
      final nestedData = payload['data'] is Map
          ? Map<String, dynamic>.from(payload['data'] as Map)
          : <String, dynamic>{};

      final userJson = nestedData['user'] is Map
          ? Map<String, dynamic>.from(nestedData['user'] as Map)
          : (payload['user'] is Map
              ? Map<String, dynamic>.from(payload['user'] as Map)
              : <String, dynamic>{});

      final tokensJson = nestedData['tokens'] is Map
          ? Map<String, dynamic>.from(nestedData['tokens'] as Map)
          : (payload['tokens'] is Map
              ? Map<String, dynamic>.from(payload['tokens'] as Map)
              : <String, dynamic>{});

      final accessToken = tokensJson['accessToken']?.toString() ?? '';
      final refreshToken = tokensJson['refreshToken']?.toString() ?? '';

      final user = AdminUser.fromJson({
        ...userJson,
        'token': accessToken,
      });

      if (accessToken.isNotEmpty) {
        await FixKaroStorageService.instance.saveAuthTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
        );
        await FixKaroStorageService.instance.setJson(
          FixKaroStorageService.keyUserData,
          {
            ...userJson,
            'role': user.role,
            'token': accessToken,
          },
        );
      }

      currentAdminNotifier.value = user;
      isAuthenticatedNotifier.value = user.hasAdminAccess;

      if (user.hasAdminAccess) {
        return true;
      }

      debugPrint('AdminRepository: login rejected: insufficient role ${user.role}');
      await FixKaroStorageService.instance.clearAuthSession();
    } catch (e) {
      debugPrint('AdminRepository: loginWithPassword failed: $e');
      rethrow;
    }
    return false;
  }

  /// Change or set password for the authenticated admin
  Future<bool> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    try {
      await ApiClient().post(
        ApiConfig.adminChangePassword,
        body: {
          if (currentPassword != null && currentPassword.isNotEmpty)
            'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
      );
      return true;
    } catch (e) {
      debugPrint('AdminRepository: changePassword failed: $e');
      return false;
    }
  }

  /// Backwards-compatible login signature now delegating to secure loginWithPassword
  Future<bool> login({required String email, required String password}) async {
    try {
      return await loginWithPassword(identifier: email, password: password);
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    try {
      final refreshToken = FixKaroStorageService.instance.getRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await ApiClient().post(
          ApiConfig.logout,
          body: {'refreshToken': refreshToken},
        );
      }
    } catch (_) {}
    await FixKaroStorageService.instance.clearAuthSession();
    currentAdminNotifier.value = null;
    isAuthenticatedNotifier.value = false;
    adminContextNotifier.value = null;
  }

  /// Calls GET /api/v1/admin/me to fetch the server-authoritative admin context
  /// (role, isAdmin, isSuperAdmin, permissions).
  ///
  /// Returns the [AdminContext] on success. Returns null if:
  ///   - the user is not ADMIN/STAFF (backend returns 403)
  ///   - network/server error
  ///
  /// Safe to call after any login — it will silently return null for non-admin users.
  Future<AdminContext?> fetchMyAdminContext() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/me',
      );
      if (res is Map<String, dynamic>) {
        final data = res['data'] is Map
            ? Map<String, dynamic>.from(res['data'] as Map)
            : res;
        final context = AdminContext.fromJson(data);
        adminContextNotifier.value = context;
        return context;
      }
    } catch (e) {
      // 403 for non-admin users is expected — swallow silently.
      debugPrint('AdminRepository: fetchMyAdminContext: $e');
    }
    adminContextNotifier.value = null;
    return null;
  }

  String? lastDashboardError;
  String? lastAdminTodayError;

  // Dashboard & Analytics
  Future<Map<String, dynamic>?> fetchDashboard({String? filter}) async {
    lastDashboardError = null;
    // 'ALL_TIME' is the backend default — omit the filter param entirely to
    // avoid HTTP 400 from backends that don't recognise the literal string.
    final effectiveFilter =
        (filter == null || filter == 'ALL_TIME') ? null : filter;

    Future<Map<String, dynamic>?> doFetch(String? f) async {
      final queryParam = f != null ? '?filter=$f' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/dashboard$queryParam',
      );
      if (res is Map<String, dynamic>) {
        if (res.containsKey('data') && res['data'] is Map) {
          return Map<String, dynamic>.from(res['data'] as Map);
        }
        return res;
      }
      return null;
    }

    try {
      final result = await doFetch(effectiveFilter);
      if (result != null) return result;
    } catch (e) {
      debugPrint('AdminRepository: fetchDashboard failed: $e');
      if (e is ApiException) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          lastDashboardError = 'UNAUTHORIZED';
          currentAdminNotifier.value = null;
          isAuthenticatedNotifier.value = false;
          return null;
        } else if (e.statusCode == 408 || e.statusCode == 0) {
          lastDashboardError = 'NETWORK_ERROR';
        } else {
          lastDashboardError = 'SERVER_ERROR: ${e.message}';
        }
      } else {
        lastDashboardError = e.toString();
      }
      // If a non-null filter caused a 400, retry without any filter param.
      if (effectiveFilter != null && lastDashboardError != 'UNAUTHORIZED') {
        try {
          return await doFetch(null);
        } catch (e2) {
          debugPrint('AdminRepository: fetchDashboard fallback failed: $e2');
        }
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchAdminToday() async {
    lastAdminTodayError = null;
    try {
      final response = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/today',
      );
      final summary = decodeAdminTodaySummary(response);
      if (summary != null) return summary;
      lastAdminTodayError = 'The server returned an invalid Today summary.';
    } catch (error) {
      debugPrint('AdminRepository: fetchAdminToday failed: $error');
      lastAdminTodayError = error is ApiException
          ? error.message
          : 'Unable to reach the operations service.';
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchDiagnostics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/diagnostics',
      );
      if (res != null && res['data'] is Map) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDiagnostics failed: $e');
    }
    return null;
  }

  // KYC Management
  Future<List<Map<String, dynamic>>> fetchKycQueue({
    String? status,
    String? documentType,
    int page = 1,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null) queryParams.add('status=$status');
      if (documentType != null) queryParams.add('documentType=$documentType');
      queryParams.add('page=$page');
      final query = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/kyc/review-queue$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchKycQueue failed: $e');
    }
    return [];
  }

  Future<bool> verifyKycDocument(
    String docId, {
    required String status,
    String? rejectionReason,
  }) async {
    try {
      final Map<String, dynamic> body = {'status': status};
      if (rejectionReason != null) body['rejectionReason'] = rejectionReason;
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/kyc/$docId',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: verifyKycDocument failed: $e');
      return false;
    }
  }

  // Worker Management
  Future<List<Map<String, dynamic>>> fetchWorkers() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/workers',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkers failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchWorkerDetail(String workerId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/workers/$workerId',
      );
      if (res != null && res['data'] is Map) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerDetail failed: $e');
    }
    return null;
  }

  Future<bool> updateWorkerVerification(
    String workerId,
    String verificationStatus,
  ) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/workers/$workerId/verification',
        body: {'verificationStatus': verificationStatus},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateWorkerVerification failed: $e');
      return false;
    }
  }

  Future<bool> updateWorkerAccountStatus(
    String workerId, {
    required String action,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {'action': action};
      if (reason != null) body['reason'] = reason;
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/workers/$workerId/account-status',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateWorkerAccountStatus failed: $e');
      return false;
    }
  }

  // Booking & Dispatch Management
  Future<List<Map<String, dynamic>>> fetchBookings({
    String? status,
    int page = 1,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null) queryParams.add('status=$status');
      queryParams.add('page=$page');
      final query = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/bookings$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBookings failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchBookingDetail(String bookingId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId',
      );
      if (res != null && res['data'] is Map) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBookingDetail failed: $e');
    }
    return null;
  }

  Future<bool> assignWorkerToBooking(
    String bookingId, {
    required String workerId,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {'workerId': workerId};
      if (reason != null) body['reason'] = reason;
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId/assign',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignWorkerToBooking failed: $e');
      return false;
    }
  }

  Future<bool> unassignWorkerFromBooking(
    String bookingId, {
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (reason != null) body['reason'] = reason;
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId/unassign',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: unassignWorkerFromBooking failed: $e');
      return false;
    }
  }

  Future<bool> cancelBookingAsAdmin(
    String bookingId, {
    required String reason,
    bool refund = false,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/bookings/$bookingId/cancel',
        body: {'reason': reason, 'refund': refund},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: cancelBookingAsAdmin failed: $e');
      return false;
    }
  }

  // Payment & Payout Financial Controls
  Future<List<Map<String, dynamic>>> fetchPayments({int page = 1}) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/payments?page=$page',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPayments failed: $e');
    }
    return [];
  }

  Future<bool> initiateRefund(
    String paymentId, {
    required int amountPaise,
    required String reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/payments/$paymentId/refund',
        body: {'amountPaise': amountPaise, 'reason': reason},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: initiateRefund failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPayouts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/payouts',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPayouts failed: $e');
    }
    return [];
  }

  Future<bool> updatePayoutStatus(
    String payoutId, {
    required String status,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {'status': status};
      if (reason != null) body['reason'] = reason;
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/payouts/$payoutId/status',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updatePayoutStatus failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchDailyReconciliation({String? date}) async {
    try {
      final query = date != null ? '?date=$date' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/reconciliation/daily$query',
      );
      if (res != null && res['data'] is Map) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDailyReconciliation failed: $e');
    }
    return null;
  }

  // Disputes & Incidents (Trust & Safety)
  Future<List<Map<String, dynamic>>> fetchDisputes() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/disputes',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDisputes failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchDisputeDetail(String disputeId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/disputes/$disputeId',
      );
      if (res != null && res['data'] is Map) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDisputeDetail failed: $e');
    }
    return null;
  }

  Future<bool> updateDisputeStatus(
    String disputeId, {
    required String status,
    String? reason,
    String? resolutionNotes,
  }) async {
    try {
      final Map<String, dynamic> body = {'status': status};
      if (reason != null) body['reason'] = reason;
      if (resolutionNotes != null) body['resolutionNotes'] = resolutionNotes;
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/disputes/$disputeId/status',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateDisputeStatus failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchIncidents({
    String? status,
    String? severity,
  }) async {
    try {
      final params = <String>[];
      if (status != null) params.add('status=$status');
      if (severity != null) params.add('severity=$severity');
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIncidents failed: $e');
    }
    return [];
  }

  Future<bool> createIncident({
    required String incidentType,
    required String severity,
    required String entityId,
    String? entityType,
    String? description,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents',
        body: {
          'incidentType': incidentType,
          'severity': severity,
          'entityId': entityId,
          'entityType': entityType ?? 'SYSTEM',
          'description': description,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createIncident failed: $e');
      return false;
    }
  }

  Future<bool> updateIncidentStatus(
    String incidentId, {
    required String status,
    String? resolutionNotes,
  }) async {
    try {
      final Map<String, dynamic> body = {'status': status};
      if (resolutionNotes != null) body['resolutionNotes'] = resolutionNotes;
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents/$incidentId',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateIncidentStatus failed: $e');
      return false;
    }
  }

  // Customer Operations Center
  Future<List<Map<String, dynamic>>> fetchCustomers({int page = 1}) async {
    final payload = await fetchCustomersPayload(page: page);
    final data = payload['data'];
    if (data is List) {
      return data.map((e) => e as Map<String, dynamic>).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> fetchCustomersPayload({
    String? query,
    String? statusFilter,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final queryParams = <String>[];
      queryParams.add('page=$page');
      queryParams.add('limit=$limit');
      if (query != null && query.trim().isNotEmpty) {
        queryParams.add('q=${Uri.encodeComponent(query.trim())}');
      }
      if (statusFilter != null &&
          statusFilter.trim().isNotEmpty &&
          statusFilter != 'ALL') {
        queryParams.add('status=${Uri.encodeComponent(statusFilter.trim())}');
      }
      final queryString = queryParams.join('&');
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customers?$queryString',
      );
      if (res != null) {
        if (res is Map<String, dynamic>) {
          if (res.containsKey('data') && res['data'] is List) {
            return res;
          }
          return res;
        }
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCustomersPayload failed: $e');
    }
    return {'data': <Map<String, dynamic>>[], 'metrics': {}, 'pagination': {}};
  }

  Future<Map<String, dynamic>?> fetchCustomerDetail(String customerId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customers/$customerId',
      );
      if (res != null && res is Map<String, dynamic>) {
        if (res.containsKey('data') && res['data'] is Map<String, dynamic>) {
          return res['data'] as Map<String, dynamic>;
        }
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCustomerDetail failed: $e');
    }
    return null;
  }

  Future<bool> updateCustomerStatus(
    String customerId,
    String status, {
    String? reason,
  }) async {
    try {
      final payload = <String, dynamic>{'status': status};
      if (reason != null && reason.isNotEmpty) {
        payload['reason'] = reason;
      }
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/customers/$customerId/status',
        body: payload,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateCustomerStatus failed: $e');
      return false;
    }
  }

  // Staff & Permissions Management
  Future<List<Map<String, dynamic>>> fetchStaffMembers({
    int page = 1,
    int limit = 20,
    String? search,
    String? role,
    String? status,
    bool hideTest = true,
  }) async {
    try {
      final qp = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
        'hideTest': hideTest.toString(),
      };
      if (search != null && search.isNotEmpty) qp['search'] = search;
      if (role != null && role != 'ALL') qp['role'] = role;
      if (status != null && status != 'ALL') qp['status'] = status;

      final queryStr = Uri(queryParameters: qp).query;
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/staff?$queryStr',
      );
      if (res != null) {
        final list = res is List ? res : (res['data'] as List?);
        if (list != null) {
          return list.map((e) => e as Map<String, dynamic>).toList();
        }
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchStaffMembers failed: $e');
      return [];
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchStaffDetail(String staffId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/staff/$staffId',
      );
      if (res != null && res is Map<String, dynamic>) {
        if (res['success'] == false) {
          throw Exception(res['error']?['message'] ?? 'Failed to load staff detail');
        }
        return res.containsKey('data') && res['data'] is Map<String, dynamic>
            ? res['data'] as Map<String, dynamic>
            : res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchStaffDetail failed: $e');
      rethrow;
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchSystemPermissionsCatalog() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/permissions',
      );
      if (res != null && res is Map<String, dynamic>) {
        return res.containsKey('data') && res['data'] is Map<String, dynamic>
            ? res['data'] as Map<String, dynamic>
            : res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSystemPermissionsCatalog failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> createStaffMember({
    required String fullName,
    required String phone,
    String? email,
    String? role,
    String? department,
    List<String>? permissions,
    String? reason,
  }) async {
    final payload = <String, dynamic>{'fullName': fullName, 'phone': phone};
    if (email != null && email.isNotEmpty) payload['email'] = email;
    if (role != null) payload['role'] = role;
    if (department != null) payload['department'] = department;
    if (permissions != null) payload['permissions'] = permissions;
    if (reason != null && reason.isNotEmpty) payload['reason'] = reason;

    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/staff',
      body: payload,
    );
    if (res is Map<String, dynamic>) {
      if (res['success'] == false) {
        throw Exception(res['error']?['message'] ?? 'Failed to provision staff');
      }
      return res;
    }
    throw Exception('Failed to provision staff account');
  }

  Future<Map<String, dynamic>> updateStaffPermissions(
    String staffId, {
    List<String>? permissions,
    String? role,
    required String reason,
  }) async {
    final payload = <String, dynamic>{'reason': reason};
    if (permissions != null) payload['permissions'] = permissions;
    if (role != null) payload['role'] = role;

    final res = await ApiClient().patch(
      '${ApiConfig.baseUrl}/api/v1/admin/staff/$staffId/permissions',
      body: payload,
    );
    if (res is Map<String, dynamic>) {
      if (res['success'] == false) {
        throw Exception(res['error']?['message'] ?? 'Failed to update permissions');
      }
      return res;
    }
    throw Exception('Failed to update staff permissions');
  }

  Future<bool> updateStaffStatus(
    String staffId,
    bool isActive, {
    required String reason,
  }) async {
    final payload = <String, dynamic>{'isActive': isActive, 'reason': reason};

    final res = await ApiClient().patch(
      '${ApiConfig.baseUrl}/api/v1/admin/staff/$staffId/status',
      body: payload,
    );
    if (res is Map<String, dynamic> && res['success'] == false) {
      throw Exception(res['error']?['message'] ?? 'Failed to update account status');
    }
    return res != null;
  }

  Future<bool> forceLogoutStaff(String staffId, {String? reason}) async {
    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/staff/$staffId/force-logout',
      body: {'reason': reason ?? 'Administrative session revocation'},
    );
    if (res is Map<String, dynamic> && res['success'] == false) {
      throw Exception(res['error']?['message'] ?? 'Failed to revoke staff sessions');
    }
    return res != null;
  }

  Future<List<Map<String, dynamic>>> fetchStaffLoginHistory(String staffId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/staff/$staffId/login-history',
      );
      if (res != null && res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (_) {}
    return [];
  }

  Future<int> bulkDisableTestAccounts() async {
    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/staff/bulk-disable-tests',
      body: {},
    );
    if (res is Map<String, dynamic> && res['success'] == true) {
      return (res['data']?['disabledCount'] as int?) ?? 0;
    }
    return 0;
  }

  // Roles Management
  Future<List<Map<String, dynamic>>> fetchAdminRoles() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/governance/roles');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminRoles failed: $e');
      rethrow;
    }
    return [];
  }

  Future<Map<String, dynamic>> createAdminRole({
    required String name,
    String? description,
    List<String>? permissionCodes,
  }) async {
    final payload = <String, dynamic>{'name': name};
    if (description != null && description.isNotEmpty) payload['description'] = description;
    if (permissionCodes != null) payload['permissionCodes'] = permissionCodes;
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/governance/roles', body: payload);
    if (res is Map<String, dynamic>) {
      if (res['success'] == false) throw Exception(res['error']?['message'] ?? 'Failed to create role');
      return res;
    }
    throw Exception('Failed to create role');
  }

  Future<Map<String, dynamic>> updateAdminRole(
    String roleId, {
    String? description,
    List<String>? permissionCodes,
  }) async {
    final payload = <String, dynamic>{};
    if (description != null) payload['description'] = description;
    if (permissionCodes != null) payload['permissionCodes'] = permissionCodes;
    final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/governance/roles/$roleId', body: payload);
    if (res is Map<String, dynamic>) {
      if (res['success'] == false) throw Exception(res['error']?['message'] ?? 'Failed to update role');
      return res;
    }
    throw Exception('Failed to update role');
  }

  Future<bool> deleteAdminRole(String roleId) async {
    final res = await ApiClient().delete('${ApiConfig.baseUrl}/api/v1/admin/governance/roles/$roleId');
    if (res is Map<String, dynamic> && res['success'] == false) {
      throw Exception(res['error']?['message'] ?? 'Failed to delete role');
    }
    return true;
  }

  // Catalog & Services Management
  Future<List<Map<String, dynamic>>> fetchServices() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/services');
      if (res is List) return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (res != null && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServices admin endpoint failed: $e, trying fallback');
      try {
        final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/services');
        if (res is List) return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (res != null && res['data'] is List) {
          return (res['data'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      } catch (e2) {
        debugPrint('AdminRepository: fetchServices fallback failed: $e2');
      }
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/categories',
      );
      if (res is List) return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (_) {
      try {
        final res = await ApiClient().get(
          '${ApiConfig.baseUrl}/api/v1/categories',
        );
        if (res is List) return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (res != null && res['data'] is List) {
          return (res['data'] as List)
              .map((e) => e as Map<String, dynamic>)
              .toList();
        }
      } catch (e) {
        debugPrint('AdminRepository: fetchCategories fallback failed: $e');
      }
    }
    return [];
  }

  Future<Map<String, dynamic>> createCategory({
    required String name,
    String? slug,
    String? description,
    String? iconUrl,
    String? imageUrl,
    int sortOrder = 0,
    bool isActive = true,
  }) async {
    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/categories',
      body: {
        'name': name,
        'slug': ?slug,
        'description': ?description,
        'iconUrl': ?iconUrl,
        'imageUrl': ?imageUrl,
        'sortOrder': sortOrder,
        'isActive': isActive,
      },
    );
    if (res is Map<String, dynamic>) return res;
    return {'success': true};
  }

  Future<bool> updateCategory(
    String id, {
    String? name,
    String? slug,
    String? description,
    String? iconUrl,
    int? sortOrder,
    bool? isActive,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/categories/$id',
        body: {
          'name': ?name,
          'slug': ?slug,
          'description': ?description,
          'iconUrl': ?iconUrl,
          'sortOrder': ?sortOrder,
          'isActive': ?isActive,
          'reason': ?reason,
        },
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: updateCategory failed: $e');
      rethrow;
    }
  }

  Future<bool> deleteCategory(String id) async {
    try {
      final res = await ApiClient().delete('${ApiConfig.baseUrl}/api/v1/admin/categories/$id');
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: deleteCategory failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createService({
    required String categoryId,
    required String title,
    String? description,
    required int basePricePaise,
    int durationMinutes = 60,
    bool isActive = true,
    String? subcategory,
    String? imageUrl,
    String? workerEligibility,
    double? commissionPercent,
    String? inclusions,
    String? exclusions,
  }) async {
    final body = <String, dynamic>{
      'categoryId': categoryId,
      'title': title,
      'description': description,
      'basePricePaise': basePricePaise,
      'durationMinutes': durationMinutes,
      'isActive': isActive,
    };
    if (subcategory != null && subcategory.isNotEmpty) body['subcategory'] = subcategory;
    if (imageUrl != null && imageUrl.isNotEmpty) body['imageUrl'] = imageUrl;
    if (workerEligibility != null && workerEligibility.isNotEmpty) body['workerEligibility'] = workerEligibility;
    if (commissionPercent != null) body['commissionPercent'] = commissionPercent;
    if (inclusions != null && inclusions.isNotEmpty) body['inclusions'] = inclusions;
    if (exclusions != null && exclusions.isNotEmpty) body['exclusions'] = exclusions;

    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/services',
      body: body,
    );
    if (res is Map<String, dynamic>) return res;
    return {'success': true};
  }

  Future<bool> updateService(
    String serviceId, {
    String? title,
    String? description,
    int? basePricePaise,
    int? durationMinutes,
    bool? isActive,
    String? subcategory,
    String? imageUrl,
    String? workerEligibility,
    double? commissionPercent,
    String? reason,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (title != null) body['title'] = title;
      if (description != null) body['description'] = description;
      if (basePricePaise != null) body['basePricePaise'] = basePricePaise;
      if (durationMinutes != null) body['durationMinutes'] = durationMinutes;
      if (isActive != null) body['isActive'] = isActive;
      if (subcategory != null) body['subcategory'] = subcategory;
      if (imageUrl != null) body['imageUrl'] = imageUrl;
      if (workerEligibility != null) body['workerEligibility'] = workerEligibility;
      if (commissionPercent != null) body['commissionPercent'] = commissionPercent;
      if (reason != null) body['reason'] = reason;

      // ApiClient._handleResponse unwraps body['data'] on 2xx; any non-null
      // response means the PATCH succeeded. ApiException is thrown on error.
      await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId',
        body: body,
      );
      return true;
    } on ApiException {
      rethrow;
    } catch (e) {
      debugPrint('AdminRepository: updateService failed: $e');
      throw Exception(e.toString());
    }
  }

  /// Convenience wrapper used by merge-duplicates and other callers.
  Future<bool> toggleServiceAvailability(
    String serviceId,
    bool isActive, {
    String reason = 'Admin status change',
  }) =>
      updateService(serviceId, isActive: isActive, reason: reason);

  // Service Price History & Area Price Overrides
  Future<List<Map<String, dynamic>>> fetchServicePriceHistory(String serviceId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/price-history',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServicePriceHistory failed: $e');
    }
    return [];
  }


  Future<Map<String, dynamic>> duplicateService(String serviceId) async {
    final res = await ApiClient().post(
      '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/duplicate',
    );
    if (res is Map<String, dynamic>) return res;
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchServiceFutureBookings(String serviceId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/future-bookings',
      );
      if (res != null && res['data'] is Map) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceFutureBookings failed: $e');
    }
    return {'count': 0, 'bookings': []};
  }

  Future<bool> bulkUpdateServiceStatus({
    required List<String> serviceIds,
    required bool isActive,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/services/bulk-status',
        body: {
          'serviceIds': serviceIds,
          'isActive': isActive,
          'reason': ?reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: bulkUpdateServiceStatus failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> bulkUpdateServicePrice({
    required List<String> serviceIds,
    required double percent,
    required String direction,
    required String reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/services/bulk-price',
        body: {
          'serviceIds': serviceIds,
          'percent': percent,
          'direction': direction,
          'reason': reason,
        },
      );
      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true};
    } catch (e) {
      debugPrint('AdminRepository: bulkUpdateServicePrice failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchServiceActivity(String serviceId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/activity',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceActivity failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> updateServicePrice(String serviceId, {required int newPricePaise, required String reason}) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/price',
        body: {'newPricePaise': newPricePaise, 'reason': reason},
      );
      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true};
    } catch (e) {
      debugPrint('AdminRepository: updateServicePrice failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchServiceAreaPrices(String serviceId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/area-prices',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceAreaPrices failed: $e');
    }
    return [];
  }

  Future<bool> upsertServiceAreaPrice(String serviceId, {required String pincode, int? customPricePaise, bool isAvailable = true}) async {
    try {
      final res = await ApiClient().put(
        '${ApiConfig.baseUrl}/api/v1/admin/services/$serviceId/area-prices/$pincode',
        body: {
          'customPricePaise': ?customPricePaise,
          'isAvailable': isAvailable,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: upsertServiceAreaPrice failed: $e');
      return false;
    }
  }

  // System Audit Logs
  Future<List<Map<String, dynamic>>> fetchAuditLogs() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/audit-logs',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAuditLogs failed: $e');
    }
    return [];
  }

  // Inventory & Spare Parts
  Future<Map<String, dynamic>?> fetchInventoryDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/inventory/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchInventoryDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchInventoryParts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/inventory/parts',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchInventoryParts failed: $e');
    }
    return [];
  }

  Future<bool> createInventoryPart({
    required String sku,
    required String name,
    required String category,
    String? brand,
    int? costPricePaise,
    int? currentStock,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/inventory/parts',
        body: {
          'sku': sku,
          'name': name,
          'category': category,
          'brand': brand ?? 'Generic',
          'costPricePaise': costPricePaise ?? 20000,
          'currentStock': currentStock ?? 10,
        },
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: createInventoryPart failed: $e');
      return false;
    }
  }

  Future<bool> adjustInventoryStock(
    String partId, {
    int? quantityChange,
    int? quantityDelta,
    String? movementType,
    required String reason,
  }) async {
    try {
      final delta = quantityDelta ?? quantityChange ?? 0;
      final type = movementType ?? (delta >= 0 ? 'STOCK_IN' : 'ADJUSTMENT');
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/inventory/adjust',
        body: {
          'partId': partId,
          'quantityDelta': delta,
          'quantityChange': delta,
          'movementType': type,
          'reason': reason,
        },
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: adjustInventoryStock failed: $e');
      return false;
    }
  }

  // Worker Attendance & Shifts
  Future<List<Map<String, dynamic>>> fetchAdminAttendance() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/attendance',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminAttendance failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchShifts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/attendance/shifts',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchShifts failed: $e');
    }
    return [];
  }

  // Warranty & Rework
  Future<List<Map<String, dynamic>>> fetchWarrantyClaims() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/warranty-claims',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWarrantyClaims failed: $e');
    }
    return [];
  }

  Future<bool> updateWarrantyClaimStatus(
    String claimId, {
    required String status,
    String? workerId,
    String? resolutionNotes,
  }) async {
    try {
      final Map<String, dynamic> body = {'status': status};
      if (workerId != null) body['workerId'] = workerId;
      if (resolutionNotes != null) body['resolutionNotes'] = resolutionNotes;

      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/warranty-claims/$claimId/status',
        body: body,
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: updateWarrantyClaimStatus failed: $e');
      return false;
    }
  }

  // Multi-City Service Areas
  Future<List<Map<String, dynamic>>> fetchServiceCities() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/service-cities',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceCities failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchServiceAreas() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/service-areas',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).map((e) {
          final map = Map<String, dynamic>.from(e as Map);
          if (map['isActive'] == null && map['isEnabled'] != null) {
            map['isActive'] = map['isEnabled'];
          }
          return map;
        }).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceAreas failed: $e');
    }
    return [];
  }

  Future<bool> createServiceCity({
    required String name,
    required String state,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/service-cities',
        body: {'name': name, 'state': state},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createServiceCity failed: $e');
      return false;
    }
  }

  Future<bool> createShift({
    required String name,
    required String startTime,
    required String endTime,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/attendance/shifts',
        body: {'name': name, 'startTime': startTime, 'endTime': endTime},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createShift failed: $e');
      return false;
    }
  }

  Future<bool> createServiceArea({
    required String cityId,
    required String pincode,
    required String areaName,
    bool isActive = true,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/service-areas',
        body: {
          'cityId': cityId,
          'pincode': pincode,
          'areaName': areaName,
          'isActive': isActive,
          'isEnabled': isActive,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createServiceArea failed: $e');
      return false;
    }
  }

  Future<bool> updateServiceArea(
    String areaId, {
    bool? isActive,
    String? areaName,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (isActive != null) {
        body['isActive'] = isActive;
        body['isEnabled'] = isActive;
      }
      if (areaName != null) body['areaName'] = areaName;

      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/service-areas/$areaId',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateServiceArea failed: $e');
      return false;
    }
  }

  Future<bool> updateServiceCity(
    String cityId, {
    bool? isActive,
    String? name,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (isActive != null) body['isActive'] = isActive;
      if (name != null) body['name'] = name;

      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/service-cities/$cityId',
        body: body,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateServiceCity failed: $e');
      return false;
    }
  }

  // 1. Notification & Announcement Center
  Future<List<Map<String, dynamic>>> fetchAnnouncements({
    String? status,
    String? targetAudience,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null) queryParams.add('status=$status');
      if (targetAudience != null) {
        queryParams.add('targetAudience=$targetAudience');
      }
      final queryStr = queryParams.isNotEmpty
          ? '?${queryParams.join('&')}'
          : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/announcements$queryStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAnnouncements failed: $e');
    }
    return [];
  }

  Future<bool> createAnnouncement({
    required String title,
    required String message,
    String priority = 'NORMAL',
    String targetAudience = 'ALL',
    String? publishAt,
    String? expiresAt,
    String status = 'PUBLISHED',
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/announcements',
        body: {
          'title': title,
          'message': message,
          'priority': priority,
          'targetAudience': targetAudience,
          'publishAt': publishAt,
          'expiresAt': expiresAt,
          'status': status,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createAnnouncement failed: $e');
      return false;
    }
  }

  Future<bool> updateAnnouncementStatus(String id, String status) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/announcements/$id',
        body: {'status': status},
      );
      return res != null;
    } catch (e) {
      debugPrint('AdminRepository: updateAnnouncementStatus failed: $e');
      return false;
    }
  }

  // 2. Centralized Platform Settings Center
  Future<Map<String, dynamic>?> fetchPlatformSettings() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/settings',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPlatformSettings failed: $e');
    }
    return null;
  }

  Future<bool> updatePlatformSettings(
    Map<String, dynamic> settingsPayload,
  ) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/settings',
        body: settingsPayload,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updatePlatformSettings failed: $e');
      return false;
    }
  }

  // 3. Secure Report Export Center
  Future<List<Map<String, dynamic>>> fetchExportHistory() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/exports/history',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchExportHistory failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> triggerReportExport({
    required String dataset,
    String format = 'CSV',
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/reports/export',
        body: {
          'dataset': dataset,
          'format': format,
        },
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: triggerReportExport failed: $e');
    }
    return null;
  }

  // 4. System Health & Telemetry Center
  Future<Map<String, dynamic>?> fetchSystemHealthMetrics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/health-metrics',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSystemHealthMetrics failed: $e');
    }
    return null;
  }

  // 5. Admin Support & Dispute Inbox
  Future<List<Map<String, dynamic>>> fetchSupportTickets({
    String? status,
    String? priority,
    String? search,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null) queryParams.add('status=$status');
      if (priority != null) queryParams.add('priority=$priority');
      if (search != null) queryParams.add('search=$search');
      final queryStr = queryParams.isNotEmpty
          ? '?${queryParams.join('&')}'
          : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/support/tickets$queryStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSupportTickets failed: $e');
    }
    return [];
  }

  Future<bool> assignSupportTicket(
    String id, {
    required String staffId,
    String? staffName,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/support/tickets/$id/assign',
        body: {'staffId': staffId, 'staffName': staffName},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignSupportTicket failed: $e');
      return false;
    }
  }

  Future<bool> escalateSupportTicket(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/support/tickets/$id/escalate',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: escalateSupportTicket failed: $e');
      return false;
    }
  }

  Future<bool> resolveSupportTicket(
    String id, {
    required String resolutionReason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/support/tickets/$id/resolve',
        body: {'resolutionReason': resolutionReason, 'status': 'RESOLVED'},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: resolveSupportTicket failed: $e');
      return false;
    }
  }

  Future<bool> addSupportTicketNote(
    String id, {
    required String content,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/support/tickets/$id/notes',
        body: {'content': content},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addSupportTicketNote failed: $e');
      return false;
    }
  }

  // 6. Admin Live Dispatch Board
  Future<Map<String, dynamic>?> fetchLiveDispatchBoard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/dispatch/board',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLiveDispatchBoard failed: $e');
    }
    return null;
  }

  Future<bool> assignWorker(String bookingId, String workerId) =>
      assignWorkerToBooking(bookingId, workerId: workerId);

  // 8. Admin Customer Loyalty & Growth Center
  Future<Map<String, dynamic>?> fetchLoyaltyOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/loyalty/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLoyaltyOverview failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchLoyaltyLedger() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/loyalty/ledger',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLoyaltyLedger failed: $e');
    }
    return [];
  }

  Future<bool> adjustLoyaltyPoints({
    required String customerId,
    required int pointsDelta,
    required String reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/loyalty/adjust-points',
        body: {
          'customerId': customerId,
          'pointsDelta': pointsDelta,
          'reason': reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: adjustLoyaltyPoints failed: $e');
      return false;
    }
  }

  // 9. Security & Risk Operations & Compliance Expiry
  Future<List<Map<String, dynamic>>> fetchRiskQueue() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/risk/queue',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRiskQueue failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchComplianceExpiryQueue() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/kyc/expiring-queue',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchComplianceExpiryQueue failed: $e');
    }
    return [];
  }

  // 10. Index 21: Advanced Automation Rules
  Future<List<Map<String, dynamic>>> fetchAutomationRules() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/automation/rules',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAutomationRules failed: $e');
    }
    return [];
  }

  Future<bool> createAutomationRule({
    required String name,
    required String description,
    required String trigger,
    required String action,
    String priority = 'NORMAL',
    int cooldownMinutes = 15,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/automation/rules',
        body: {
          'name': name,
          'description': description,
          'trigger': trigger,
          'action': action,
          'priority': priority,
          'cooldownMinutes': cooldownMinutes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createAutomationRule failed: $e');
      return false;
    }
  }

  Future<bool> toggleAutomationRule(String id, bool isEnabled) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/automation/rules/$id',
        body: {'isEnabled': isEnabled},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: toggleAutomationRule failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchAutomationLogs() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/automation/logs',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAutomationLogs failed: $e');
    }
    return [];
  }

  Future<bool> testAutomationRule(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/automation/rules/$id/test',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: testAutomationRule failed: $e');
      return false;
    }
  }

  // 11. Index 22: Customer CRM & Lifecycle
  Future<Map<String, dynamic>?> fetchCustomerCrmOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/crm/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCustomerCrmOverview failed: $e');
    }
    return null;
  }

  Future<bool> addCustomerCrmNote({
    required String customerId,
    required String content,
    bool followUpRequired = false,
    String followUpOutcome = 'PENDING',
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/crm/notes',
        body: {
          'customerId': customerId,
          'content': content,
          'followUpRequired': followUpRequired,
          'followUpOutcome': followUpOutcome,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addCustomerCrmNote failed: $e');
      return false;
    }
  }

  // 12. Index 23: Supplier & Vendor Management
  Future<List<Map<String, dynamic>>> fetchSuppliers() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/suppliers',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSuppliers failed: $e');
    }
    return [];
  }

  Future<bool> createSupplier({
    required String name,
    required String phone,
    String? contactPerson,
    String? email,
    List<String>? categoriesSupplied,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/suppliers',
        body: {
          'name': name,
          'phone': phone,
          'contactPerson': contactPerson,
          'email': email,
          'categoriesSupplied': categoriesSupplied,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createSupplier failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPurchaseOrders() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/suppliers/purchase-orders',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPurchaseOrders failed: $e');
    }
    return [];
  }

  Future<bool> createPurchaseOrder({
    required String supplierId,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/suppliers/purchase-orders',
        body: {'supplierId': supplierId, 'items': items},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createPurchaseOrder failed: $e');
      return false;
    }
  }

  Future<bool> receivePurchaseOrder(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/suppliers/purchase-orders/$id/receive',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: receivePurchaseOrder failed: $e');
      return false;
    }
  }

  // 13. Index 24: Service Quality & Incident Intelligence
  Future<Map<String, dynamic>?> fetchQualityOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/quality/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchQualityOverview failed: $e');
    }
    return null;
  }

  Future<bool> createQualityIncident({
    required String category,
    required String description,
    String severity = 'MEDIUM',
    String? bookingId,
    String? workerId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/quality/incidents',
        body: {
          'category': category,
          'description': description,
          'severity': severity,
          'bookingId': bookingId,
          'workerId': workerId,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createQualityIncident failed: $e');
      return false;
    }
  }

  Future<bool> updateQualityIncident(
    String id, {
    String? status,
    String? rootCause,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/quality/incidents/$id',
        body: {'status': status, 'rootCause': rootCause},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateQualityIncident failed: $e');
      return false;
    }
  }

  // 14. Index 25: Admin Approval & Business Rule Engine
  Future<List<Map<String, dynamic>>> fetchApprovalRequests() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/approvals/requests',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchApprovalRequests failed: $e');
    }
    return [];
  }

  Future<bool> createApprovalRequest({
    required String entityType,
    required String actionType,
    required String reason,
    int amountRupees = 0,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/approvals/requests',
        body: {
          'entityType': entityType,
          'actionType': actionType,
          'reason': reason,
          'amountRupees': amountRupees,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createApprovalRequest failed: $e');
      return false;
    }
  }

  Future<bool> processApprovalRequest(
    String id, {
    required String decision,
    String? rejectionReason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/approvals/requests/$id/process',
        body: {'decision': decision, 'rejectionReason': rejectionReason},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: processApprovalRequest failed: $e');
      return false;
    }
  }

  // 15. Index 26: Business Intelligence
  Future<Map<String, dynamic>?> fetchBusinessIntelligenceOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/bi/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchBusinessIntelligenceOverview failed: $e',
      );
    }
    return null;
  }

  // 16. Index 27: Workforce Capacity Planning
  Future<Map<String, dynamic>?> fetchWorkforceCapacityOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/capacity/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkforceCapacityOverview failed: $e');
    }
    return null;
  }

  // 17. Index 28: Pricing & Unit Economics
  Future<Map<String, dynamic>?> fetchPricingUnitEconomics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/pricing/unit-economics',
      );
      if (res is Map<String, dynamic>) {
        if (res.containsKey('unitEconomics')) {
          return res;
        }
        if (res['data'] is Map<String, dynamic>) {
          return res['data'] as Map<String, dynamic>;
        }
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPricingUnitEconomics failed: $e');
      rethrow;
    }
    return null;
  }

  Future<Map<String, dynamic>?> simulatePricingScenario({
    required int basePriceRupees,
    required int commissionPercent,
    required int workerPayoutPercent,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/pricing/simulate',
        body: {
          'basePriceRupees': basePriceRupees,
          'commissionPercent': commissionPercent,
          'workerPayoutPercent': workerPayoutPercent,
        },
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: simulatePricingScenario failed: $e');
    }
    return null;
  }

  // 18. Index 29: Data Governance & Compliance
  Future<Map<String, dynamic>?> fetchDataGovernanceOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/governance/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDataGovernanceOverview failed: $e');
    }
    return null;
  }

  // 19. Index 30: Feature Flags & Experimentation
  Future<List<Map<String, dynamic>>> fetchFeatureFlags() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/feature-flags',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFeatureFlags failed: $e');
    }
    return [];
  }

  Future<bool> createFeatureFlag({
    required String key,
    required String name,
    String? description,
    String? environment,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/feature-flags',
        body: {
          'key': key,
          'name': name,
          'description': description,
          'environment': environment ?? 'PRODUCTION',
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createFeatureFlag failed: $e');
      return false;
    }
  }

  Future<bool> toggleFeatureFlag(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/feature-flags/$id/toggle',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: toggleFeatureFlag failed: $e');
      return false;
    }
  }

  Future<bool> deleteFeatureFlag(String id) async {
    try {
      final res = await ApiClient().delete(
        '${ApiConfig.baseUrl}/api/v1/admin/feature-flags/$id',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: deleteFeatureFlag failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchExperiments() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/experiments',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchExperiments failed: $e');
    }
    return [];
  }

  Future<bool> createExperiment({
    required String name,
    required String hypothesis,
    String? startDate,
    String? endDate,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/experiments',
        body: {
          'name': name,
          'hypothesis': hypothesis,
          'startDate': startDate,
          'endDate': endDate,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createExperiment failed: $e');
      return false;
    }
  }

  Future<bool> updateExperimentStatus(String id, String status) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/experiments/$id/status',
        body: {'status': status},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateExperimentStatus failed: $e');
      return false;
    }
  }

  // 20. Index 31: SLA & Escalation Control
  Future<Map<String, dynamic>?> fetchSlaDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/sla/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSlaDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchSlaPolicies() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/sla/policies',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSlaPolicies failed: $e');
    }
    return [];
  }

  Future<bool> updateSlaPolicy(String id, Map<String, dynamic> updates) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/sla/policies/$id',
        body: updates,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateSlaPolicy failed: $e');
      return false;
    }
  }

  Future<bool> createEscalation({
    required String entityType,
    required String entityId,
    String? slaPolicy,
    String? escalationOwner,
    String? escalationReason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/sla/escalations',
        body: {
          'entityType': entityType,
          'entityId': entityId,
          'slaPolicy': slaPolicy,
          'escalationOwner': escalationOwner,
          'escalationReason': escalationReason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createEscalation failed: $e');
      return false;
    }
  }

  Future<bool> resolveEscalation(String id, {String? resolutionNote}) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/sla/escalations/$id/resolve',
        body: {'resolutionNote': resolutionNote},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: resolveEscalation failed: $e');
      return false;
    }
  }

  // 21. Index 32: Revenue Leakage & Exception Control
  Future<Map<String, dynamic>?> fetchFinancialExceptions() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/revenue-leakage/exceptions',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFinancialExceptions failed: $e');
    }
    return null;
  }

  Future<bool> updateFinancialExceptionStatus(
    String id, {
    required String status,
    String? resolutionReason,
    String? note,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/revenue-leakage/exceptions/$id/status',
        body: {
          'status': status,
          'resolutionReason': resolutionReason,
          'note': note,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateFinancialExceptionStatus failed: $e');
      return false;
    }
  }

  Future<bool> assignFinancialException(String id, String assignTo) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/revenue-leakage/exceptions/$id/assign',
        body: {'assignTo': assignTo},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignFinancialException failed: $e');
      return false;
    }
  }

  // 22. Index 33: Admin Task & Workflow Center
  Future<Map<String, dynamic>?> fetchAdminTasks({
    String? owner,
    String? status,
    String? priority,
  }) async {
    try {
      final queryParams = <String>[];
      if (owner != null && owner.isNotEmpty) queryParams.add('owner=$owner');
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=$status');
      }
      if (priority != null && priority.isNotEmpty) {
        queryParams.add('priority=$priority');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/tasks$qStr',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminTasks failed: $e');
    }
    return null;
  }

  Future<bool> createAdminTask({
    required String title,
    String? description,
    required String priority,
    String? owner,
    String? dueDate,
    String? sourceEntityType,
    String? sourceEntityId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/tasks',
        body: {
          'title': title,
          'description': description,
          'priority': priority,
          'owner': owner,
          'dueDate': dueDate,
          'sourceEntityType': sourceEntityType,
          'sourceEntityId': sourceEntityId,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createAdminTask failed: $e');
      return false;
    }
  }

  Future<bool> updateAdminTask(
    String id, {
    String? status,
    String? priority,
    String? dueDate,
    String? note,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/tasks/$id',
        body: {
          'status': status,
          'priority': priority,
          'dueDate': dueDate,
          'note': note,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateAdminTask failed: $e');
      return false;
    }
  }

  Future<bool> assignAdminTask(String id, String assignTo) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/tasks/$id/assign',
        body: {'assignTo': assignTo},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignAdminTask failed: $e');
      return false;
    }
  }

  // 23. Index 34: API & Integration Control
  Future<List<Map<String, dynamic>>> fetchIntegrations() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIntegrations failed: $e');
    }
    return [];
  }

  Future<bool> toggleIntegration(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations/$id/toggle',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: toggleIntegration failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> testIntegrationConnection(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations/$id/test',
        body: {},
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: testIntegrationConnection failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchIntegrationFailures() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations/failures',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIntegrationFailures failed: $e');
    }
    return [];
  }

  Future<bool> retryIntegrationOperation(String failureId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations/failures/$failureId/retry',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: retryIntegrationOperation failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchIntegrationEvents() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/integrations/events',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIntegrationEvents failed: $e');
    }
    return [];
  }

  // 24. Index 35: API & Webhook Event Center
  Future<List<Map<String, dynamic>>> fetchApiEvents() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/api-events',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchApiEvents failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchWebhooks() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/webhooks',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWebhooks failed: $e');
    }
    return [];
  }

  Future<bool> createWebhook({
    required String name,
    required String endpoint,
    required List<String> eventTypes,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/webhooks',
        body: {'name': name, 'endpoint': endpoint, 'eventTypes': eventTypes},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createWebhook failed: $e');
      return false;
    }
  }

  Future<bool> toggleWebhook(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/webhooks/$id/toggle',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: toggleWebhook failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchWebhookDeliveries() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/webhooks/deliveries',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWebhookDeliveries failed: $e');
    }
    return [];
  }

  Future<bool> retryWebhookDelivery(String deliveryId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/webhooks/deliveries/$deliveryId/retry',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: retryWebhookDelivery failed: $e');
      return false;
    }
  }

  // 25. Index 36: Customer Communication Campaign Center
  Future<List<Map<String, dynamic>>> fetchCampaigns() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/campaigns',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCampaigns failed: $e');
    }
    return [];
  }

  Future<bool> createCampaign({
    required String name,
    String? objective,
    required String channel,
    required String messageTemplate,
    Map<String, dynamic>? audience,
    String? startDate,
    String? endDate,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/campaigns',
        body: {
          'name': name,
          'objective': objective,
          'channel': channel,
          'messageTemplate': messageTemplate,
          'audience': audience,
          'startDate': startDate,
          'endDate': endDate,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createCampaign failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> previewCampaignAudience(
    Map<String, dynamic> audience,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/campaigns/preview-audience',
        body: {'audience': audience},
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: previewCampaignAudience failed: $e');
    }
    return null;
  }

  Future<bool> approveCampaign(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/campaigns/$id/approve',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: approveCampaign failed: $e');
      return false;
    }
  }

  Future<bool> launchCampaign(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/campaigns/$id/launch',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: launchCampaign failed: $e');
      return false;
    }
  }

  // 26. Index 37: Refund & Compensation Policy Engine
  Future<List<Map<String, dynamic>>> fetchCompensationPolicies() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/compensation/policies',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCompensationPolicies failed: $e');
    }
    return [];
  }

  Future<bool> createCompensationPolicy({
    required String name,
    String? bookingContext,
    required String triggerReason,
    required String compensationType,
    int? refundPercentage,
    int? maxAmountRupees,
    bool? requiresApproval,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/compensation/policies',
        body: {
          'name': name,
          'bookingContext': bookingContext,
          'triggerReason': triggerReason,
          'compensationType': compensationType,
          'refundPercentage': refundPercentage,
          'maxAmountRupees': maxAmountRupees,
          'requiresApproval': requiresApproval,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createCompensationPolicy failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> evaluateCompensationPolicy({
    required String bookingId,
    required String triggerReason,
    num? bookingTotalRupees,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/compensation/evaluate',
        body: {
          'bookingId': bookingId,
          'triggerReason': triggerReason,
          'bookingTotalRupees': bookingTotalRupees,
        },
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: evaluateCompensationPolicy failed: $e');
    }
    return null;
  }

  Future<bool> executeCompensation({
    required String bookingId,
    required String policyId,
    num? refundAmountRupees,
    num? creditAmountRupees,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/compensation/execute',
        body: {
          'bookingId': bookingId,
          'policyId': policyId,
          'refundAmountRupees': refundAmountRupees,
          'creditAmountRupees': creditAmountRupees,
          'reason': reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeCompensation failed: $e');
      return false;
    }
  }

  // 27. Index 38: Admin Document & Evidence Vault
  Future<List<Map<String, dynamic>>> fetchAdminDocuments({
    String? entityType,
    String? entityId,
  }) async {
    try {
      final queryParams = <String>[];
      if (entityType != null && entityType.isNotEmpty) {
        queryParams.add('entityType=$entityType');
      }
      if (entityId != null && entityId.isNotEmpty) {
        queryParams.add('entityId=$entityId');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/documents$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminDocuments failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchAdminDocumentDetail(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/documents/$id',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminDocumentDetail failed: $e');
    }
    return null;
  }

  Future<bool> uploadDocumentVersion(String id, String filename) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/documents/$id/version',
        body: {'filename': filename},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: uploadDocumentVersion failed: $e');
      return false;
    }
  }

  Future<bool> attachEvidence({
    required String linkedEntityType,
    required String linkedEntityId,
    String? docType,
    required String filename,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/documents/attach-evidence',
        body: {
          'linkedEntityType': linkedEntityType,
          'linkedEntityId': linkedEntityId,
          'docType': docType,
          'filename': filename,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: attachEvidence failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchDocumentAccessLogs() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/documents/access-logs',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDocumentAccessLogs failed: $e');
    }
    return [];
  }

  // 28. Index 39: Real-Time Operations Command Center
  Future<Map<String, dynamic>?> fetchOpsCommandFeed() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/ops-command/feed',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOpsCommandFeed failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchOpsAlerts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/ops-command/alerts',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOpsAlerts failed: $e');
    }
    return [];
  }

  Future<bool> acknowledgeOpsAlert(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/ops-command/alerts/$id/acknowledge',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: acknowledgeOpsAlert failed: $e');
      return false;
    }
  }

  Future<bool> assignOpsAlert(String id, String assignTo) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/ops-command/alerts/$id/assign',
        body: {'assignTo': assignTo},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignOpsAlert failed: $e');
      return false;
    }
  }

  Future<bool> resolveOpsAlert(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/ops-command/alerts/$id/resolve',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: resolveOpsAlert failed: $e');
      return false;
    }
  }

  // 29. Index 40: Business Forecasting & Planning Center
  Future<Map<String, dynamic>?> fetchForecastingOverview() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/forecasting/overview',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchForecastingOverview failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> simulateForecastingScenario({
    String? scenarioType,
    num? demandGrowthPercent,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/forecasting/simulate-scenario',
        body: {
          'scenarioType': scenarioType,
          'demandGrowthPercent': demandGrowthPercent,
        },
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: simulateForecastingScenario failed: $e');
    }
    return null;
  }

  // 30. Index 41: Partner & Business Accounts Center
  Future<List<Map<String, dynamic>>> fetchB2bAccounts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchB2bAccounts failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchB2bAccountDetail(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts/$id',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchB2bAccountDetail failed: $e');
    }
    return null;
  }

  Future<bool> createB2bAccount({
    required String companyName,
    String? businessType,
    required String contactPerson,
    required String email,
    String? phone,
    String? gstin,
    String? billingAddress,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts',
        body: {
          'companyName': companyName,
          'businessType': businessType,
          'contactPerson': contactPerson,
          'email': email,
          'phone': phone,
          'gstin': gstin,
          'billingAddress': billingAddress,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createB2bAccount failed: $e');
      return false;
    }
  }

  Future<bool> updateB2bAccountStatus(String id, String accountStatus) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts/$id/status',
        body: {'accountStatus': accountStatus},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateB2bAccountStatus failed: $e');
      return false;
    }
  }

  Future<bool> assignB2bManager(String id, String accountManagerId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts/$id/assign-manager',
        body: {'accountManagerId': accountManagerId},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignB2bManager failed: $e');
      return false;
    }
  }

  Future<bool> addB2bNote(String id, String note) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/b2b/accounts/$id/notes',
        body: {'note': note},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addB2bNote failed: $e');
      return false;
    }
  }

  // 31. Index 42: Backup & Disaster Recovery Control Center
  Future<Map<String, dynamic>?> fetchDrDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/dr/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDrDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchDrHistory() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/dr/history',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDrHistory failed: $e');
    }
    return [];
  }

  Future<bool> verifyDrBackup(String backupId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/dr/verify/$backupId',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: verifyDrBackup failed: $e');
      return false;
    }
  }

  // 32. Index 43: Subscription & Membership Management Center
  Future<List<Map<String, dynamic>>> fetchMembershipPlans() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/plans',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchMembershipPlans failed: $e');
    }
    return [];
  }

  Future<bool> createMembershipPlan({
    required String name,
    String? description,
    required num priceRupees,
    String? billingPeriod,
    List<String>? benefits,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/plans',
        body: {
          'name': name,
          'description': description,
          'priceRupees': priceRupees,
          'billingPeriod': billingPeriod,
          'benefits': benefits,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createMembershipPlan failed: $e');
      return false;
    }
  }

  Future<bool> updateMembershipPlan(
    String id,
    Map<String, dynamic> updates,
  ) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/plans/$id',
        body: updates,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateMembershipPlan failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchMembershipSubscribers() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/subscribers',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchMembershipSubscribers failed: $e');
    }
    return [];
  }

  Future<bool> grantMembership({
    required String customerId,
    required String planId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/subscribers/grant',
        body: {'customerId': customerId, 'planId': planId},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: grantMembership failed: $e');
      return false;
    }
  }

  Future<bool> revokeMembership(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/memberships/subscribers/$id/revoke',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: revokeMembership failed: $e');
      return false;
    }
  }

  // 33. Index 44: Worker Recruitment & Onboarding Center
  Future<List<Map<String, dynamic>>> fetchRecruitmentCandidates() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/recruitment/candidates',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRecruitmentCandidates failed: $e');
    }
    return [];
  }

  Future<bool> createRecruitmentCandidate({
    required String fullName,
    required String phone,
    String? city,
    String? primarySkill,
    num? experienceYears,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recruitment/candidates',
        body: {
          'fullName': fullName,
          'phone': phone,
          'city': city,
          'primarySkill': primarySkill,
          'experienceYears': experienceYears,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createRecruitmentCandidate failed: $e');
      return false;
    }
  }

  Future<bool> updateCandidateStage(
    String id, {
    required String stage,
    String? note,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/recruitment/candidates/$id/stage',
        body: {'stage': stage, 'note': note},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateCandidateStage failed: $e');
      return false;
    }
  }

  Future<bool> convertCandidateToWorker(String id) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recruitment/candidates/$id/convert-to-worker',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: convertCandidateToWorker failed: $e');
      return false;
    }
  }

  // 34. Index 45: Worker Training & Certification Center
  Future<List<Map<String, dynamic>>> fetchTrainingCourses() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/training/courses',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTrainingCourses failed: $e');
    }
    return [];
  }

  Future<bool> createTrainingCourse({
    required String courseName,
    required String category,
    String? description,
    bool? required,
    num? durationHours,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/training/courses',
        body: {
          'courseName': courseName,
          'category': category,
          'description': description,
          'required': required,
          'durationHours': durationHours,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createTrainingCourse failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchTrainingEnrollments() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/training/enrollments',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTrainingEnrollments failed: $e');
    }
    return [];
  }

  Future<bool> enrollWorkerInTraining({
    required String workerId,
    required String courseId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/training/enroll',
        body: {'workerId': workerId, 'courseId': courseId},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: enrollWorkerInTraining failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCertifications() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/training/certifications',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCertifications failed: $e');
    }
    return [];
  }

  Future<bool> issueWorkerCertification({
    required String workerId,
    required String certificationType,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/training/certifications/issue',
        body: {'workerId': workerId, 'certificationType': certificationType},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: issueWorkerCertification failed: $e');
      return false;
    }
  }

  // 35. Index 46: Procurement & Cost Management Center
  Future<List<Map<String, dynamic>>> fetchProcurementRequests() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/procurement/requests',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchProcurementRequests failed: $e');
    }
    return [];
  }

  Future<bool> createProcurementRequest({
    required String itemName,
    required num quantity,
    required num estimatedCostRupees,
    String? reason,
    String? priority,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/procurement/requests',
        body: {
          'itemName': itemName,
          'quantity': quantity,
          'estimatedCostRupees': estimatedCostRupees,
          'reason': reason,
          'priority': priority,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createProcurementRequest failed: $e');
      return false;
    }
  }

  Future<bool> updateProcurementStatus(String id, String status) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/procurement/requests/$id/status',
        body: {'status': status},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateProcurementStatus failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchProcurementAnalytics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/procurement/analytics',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchProcurementAnalytics failed: $e');
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 47: Multi-City & Branch Operations Command Center
  // ══════════════════════════════════════════════════════════════════════════════

  Future<bool> executeRecoveryAction(
    String id, {
    required String actionType,
    String? note,
    num? creditRupees,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/cases/$id/execute-action',
        body: {
          'actionType': actionType,
          'note': note,
          'creditRupees': creditRupees,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeRecoveryAction failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchRecoveryAnalytics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/analytics',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRecoveryAnalytics failed: $e');
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 49: Worker Incentive & Performance Program Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> fetchIncentivePrograms() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incentives/programs',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIncentivePrograms failed: $e');
    }
    return [];
  }

  Future<bool> createIncentiveProgram({
    required String programName,
    required num targetJobs,
    required num rewardRupees,
    String? description,
    String? category,
    String? city,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incentives/programs',
        body: {
          'programName': programName,
          'targetJobs': targetJobs,
          'rewardRupees': rewardRupees,
          'description': description,
          'category': category,
          'city': city,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createIncentiveProgram failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchWorkerIncentiveProgress({
    String? programId,
  }) async {
    try {
      String query = programId != null ? '?programId=$programId' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incentives/worker-progress$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerIncentiveProgress failed: $e');
    }
    return [];
  }

  Future<bool> approveWorkerIncentiveReward(String progressId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incentives/approve-reward',
        body: {'progressId': progressId},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: approveWorkerIncentiveReward failed: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 50: External Service Partner Network Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> fetchExternalPartners({
    String? city,
    String? stage,
  }) async {
    try {
      String query = '';
      if (city != null) query += 'city=$city&';
      if (stage != null) query += 'stage=$stage&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/partners?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchExternalPartners failed: $e');
    }
    return [];
  }

  Future<bool> createExternalPartner({
    required String legalName,
    required String contactEmail,
    String? partnerType,
    List<String>? services,
    List<String>? cities,
    String? contactPerson,
    String? contactPhone,
    num? commissionPct,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/partners',
        body: {
          'legalName': legalName,
          'contactEmail': contactEmail,
          'partnerType': partnerType,
          'services': services,
          'cities': cities,
          'contactPerson': contactPerson,
          'contactPhone': contactPhone,
          'commissionPct': commissionPct,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createExternalPartner failed: $e');
      return false;
    }
  }

  Future<bool> updateExternalPartnerStage(
    String id,
    String onboardingStage,
  ) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/partners/$id/stage',
        body: {'onboardingStage': onboardingStage},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateExternalPartnerStage failed: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 51: Data Import & Migration Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> fetchImportJobs() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/import/jobs',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchImportJobs failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> previewDataImport(
    String datasetType,
    List<Map<String, dynamic>> payloadRows,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/import/preview',
        body: {'datasetType': datasetType, 'payloadRows': payloadRows},
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: previewDataImport failed: $e');
    }
    return null;
  }

  Future<bool> executeDataImport(
    String datasetType,
    List<Map<String, dynamic>> payloadRows,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/import/execute',
        body: {'datasetType': datasetType, 'payloadRows': payloadRows},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeDataImport failed: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 52: Admin Change Management Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> fetchChangeRequests({
    String? status,
    String? riskLevel,
  }) async {
    try {
      String query = '';
      if (status != null) query += 'status=$status&';
      if (riskLevel != null) query += 'riskLevel=$riskLevel&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/changes?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchChangeRequests failed: $e');
    }
    return [];
  }

  Future<bool> createChangeRequest({
    required String title,
    required String affectedSystem,
    required String riskLevel,
    String? description,
    String? priority,
    String? rollbackPlan,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/changes',
        body: {
          'title': title,
          'affectedSystem': affectedSystem,
          'riskLevel': riskLevel,
          'description': description,
          'priority': priority,
          'rollbackPlan': rollbackPlan,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createChangeRequest failed: $e');
      return false;
    }
  }

  Future<bool> updateChangeRequestStatus(String id, String status) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/changes/$id/status',
        body: {'status': status},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateChangeRequestStatus failed: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 53: Operational Cost & Resource Planning Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<Map<String, dynamic>?> fetchCostDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/cost-planning/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCostDashboard failed: $e');
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════════
  // INDEX 54: Admin Knowledge & SOP Center
  // ══════════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> fetchKnowledgeArticles({
    String? category,
    String? search,
  }) async {
    try {
      String query = '';
      if (category != null) query += 'category=$category&';
      if (search != null) query += 'search=$search&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/knowledge/articles?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchKnowledgeArticles failed: $e');
    }
    return [];
  }

  Future<bool> createKnowledgeArticle({
    required String title,
    required String content,
    String? category,
    List<String>? tags,
    bool mandatoryAckRequired = false,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/knowledge/articles',
        body: {
          'title': title,
          'content': content,
          'category': category,
          'tags': tags,
          'mandatoryAckRequired': mandatoryAckRequired,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createKnowledgeArticle failed: $e');
      return false;
    }
  }

  // Step 76: Multi-City & Branch Operations Command Center
  Future<List<Map<String, dynamic>>> fetchBranchOperatingUnits({
    String? city,
    String? status,
  }) async {
    try {
      String query = '';
      if (city != null) query += 'city=$city&';
      if (status != null) query += 'status=$status&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchOperatingUnits failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchBranchById(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchById failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> createBranchOperatingUnit({
    required String city,
    required String branchName,
    num capacityTarget = 100,
    num bookingCapacityTarget = 300,
    String? operatingManagerId,
    String? operatingManagerName,
    String? contactEmail,
    String? contactPhone,
    List<String>? serviceCoverage,
    String? launchDate,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/branches',
        body: {
          'city': city,
          'branchName': branchName,
          'capacityTarget': capacityTarget,
          'bookingCapacityTarget': bookingCapacityTarget,
          'operatingManagerId': ?operatingManagerId,
          'operatingManagerName': ?operatingManagerName,
          'contactEmail': ?contactEmail,
          'contactPhone': ?contactPhone,
          'serviceCoverage': ?serviceCoverage,
          'launchDate': ?launchDate,
        },
      );
      if (res != null && res['success'] == true) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: createBranchOperatingUnit failed: $e');
    }
    return null;
  }

  Future<bool> updateBranch(String id, Map<String, dynamic> updates) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id',
        body: updates,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateBranch failed: $e');
      return false;
    }
  }

  Future<bool> updateBranchStatus(String id, String status) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/status',
        body: {'status': status},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateBranchStatus failed: $e');
      return false;
    }
  }

  Future<bool> assignBranchManager(
    String id,
    String operatingManagerId, {
    String? operatingManagerName,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/assign-manager',
        body: {
          'operatingManagerId': operatingManagerId,
          'operatingManagerName': ?operatingManagerName,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignBranchManager failed: $e');
      return false;
    }
  }

  Future<bool> removeBranchManager(String id) async {
    try {
      await ApiClient().delete(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/manager',
      );
      return true;
    } catch (e) {
      debugPrint('AdminRepository: removeBranchManager failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchBranchReadiness(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/readiness',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchReadiness failed: $e');
    }
    return null;
  }

  Future<bool> updateBranchReadiness(
    String id,
    Map<String, String> checklist, {
    String? overallStatus,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/readiness',
        body: {
          'checklist': checklist,
          'overallStatus': ?overallStatus,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateBranchReadiness failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchBranchKpiDashboard(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/kpi',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchKpiDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchBranchCapacityGaps(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/$id/capacity-gaps',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchCapacityGaps failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchBranchCityComparison({
    String? cities,
  }) async {
    try {
      String query = cities != null
          ? 'cities=${Uri.encodeComponent(cities)}'
          : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/city-comparison?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchCityComparison failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchBranchAlerts({
    String? branchId,
    String? city,
  }) async {
    try {
      String query = '';
      if (branchId != null) query += 'branchId=$branchId&';
      if (city != null) query += 'city=$city&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/branches/alerts?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBranchAlerts failed: $e');
    }
    return [];
  }

  Future<bool> acknowledgeSop(String articleId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/knowledge/articles/$articleId/acknowledge',
        body: {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: acknowledgeSop failed: $e');
      return false;
    }
  }

  // Step 77: Customer Service Recovery & Retention Center
  Future<List<Map<String, dynamic>>> fetchRecoveryQueue({
    String? status,
    String? trigger,
    String? severity,
  }) async {
    try {
      String query = '';
      if (status != null) query += 'status=$status&';
      if (trigger != null) query += 'trigger=$trigger&';
      if (severity != null) query += 'severity=$severity&';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/queue?$query',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRecoveryQueue failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchRecoveryCaseDetail(String id) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/cases/$id',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRecoveryCaseDetail failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> createRecoveryCase({
    required String customerId,
    String? customerName,
    required String bookingId,
    required String trigger,
    String? severity,
    String? complaint,
    String? serviceCategory,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/cases',
        body: {
          'customerId': customerId,
          'customerName': ?customerName,
          'bookingId': bookingId,
          'trigger': trigger,
          'severity': ?severity,
          'complaint': ?complaint,
          'serviceCategory': ?serviceCategory,
        },
      );
      if (res != null && res['success'] == true) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: createRecoveryCase failed: $e');
    }
    return null;
  }

  Future<bool> updateRecoveryCaseStatus(
    String id,
    String status, {
    String? outcome,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/cases/$id/status',
        body: {'status': status, 'outcome': ?outcome},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateRecoveryCaseStatus failed: $e');
      return false;
    }
  }

  Future<bool> executeServiceRecoveryAction(
    String id, {
    required String actionType,
    String? note,
    num? creditRupees,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/cases/$id/execute-action',
        body: {
          'actionType': actionType,
          'note': ?note,
          'creditRupees': ?creditRupees,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeRecoveryAction failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRecoveryPlaybooks() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/playbooks',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchRecoveryPlaybooks failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createRecoveryPlaybook({
    required String title,
    required String trigger,
    required String severity,
    String? serviceCategory,
    String? customerSegment,
    List<String>? allowedActions,
    num? maxCreditRupees,
    bool? requiresApproval,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/recovery/playbooks',
        body: {
          'title': title,
          'trigger': trigger,
          'severity': severity,
          'serviceCategory': ?serviceCategory,
          'customerSegment': ?customerSegment,
          'allowedActions': ?allowedActions,
          'maxCreditRupees': ?maxCreditRupees,
          'requiresApproval': ?requiresApproval,
        },
      );
      if (res != null && res['success'] == true) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: createRecoveryPlaybook failed: $e');
    }
    return null;
  }

  // Step 78: Gift Cards & Stored Vouchers
  Future<List<Map<String, dynamic>>> fetchGiftCards({String? status}) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/gift-cards$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchGiftCards failed: $e');
    }
    return [];
  }

  Future<bool> createGiftCard({
    required double initialBalance,
    String? recipientEmail,
    int validDays = 365,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/gift-cards',
        body: {
          'initialBalance': initialBalance,
          'recipientEmail': ?recipientEmail,
          'validDays': validDays,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createGiftCard failed: $e');
      return false;
    }
  }

  // Step 79: Review Moderation & Content Safety
  Future<List<Map<String, dynamic>>> fetchReviewModerationQueue({
    String? moderationStatus,
    String? reportReason,
  }) async {
    try {
      final queryParams = <String>[];
      if (moderationStatus != null && moderationStatus.isNotEmpty) {
        queryParams.add(
          'moderationStatus=${Uri.encodeComponent(moderationStatus)}',
        );
      }
      if (reportReason != null && reportReason.isNotEmpty) {
        queryParams.add('reportReason=${Uri.encodeComponent(reportReason)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/reviews/moderation-queue$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReviewModerationQueue failed: $e');
    }
    return [];
  }

  Future<bool> moderateReview(
    String reviewId, {
    required String action,
    String? adminNotes,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/reviews/moderation/$reviewId',
        body: {
          'action': action,
          'adminNotes': ?adminNotes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: moderateReview failed: $e');
      return false;
    }
  }

  // Step 80: Service Waitlist & Demand Capture
  Future<List<Map<String, dynamic>>> fetchWaitlistRecords({
    String? status,
    String? serviceId,
    String? pinCode,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      if (serviceId != null && serviceId.isNotEmpty) {
        queryParams.add('serviceId=${Uri.encodeComponent(serviceId)}');
      }
      if (pinCode != null && pinCode.isNotEmpty) {
        queryParams.add('pinCode=${Uri.encodeComponent(pinCode)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/waitlist$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWaitlistRecords failed: $e');
    }
    return [];
  }

  Future<bool> createWaitlistRecord({
    required String customerId,
    required String serviceId,
    required String city,
    required String pinCode,
    String? preferredSlot,
    int priorityScore = 0,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/waitlist',
        body: {
          'customerId': customerId,
          'serviceId': serviceId,
          'city': city,
          'pinCode': pinCode,
          'preferredSlot': ?preferredSlot,
          'priorityScore': priorityScore,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createWaitlistRecord failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> triggerWaitlistMatching({
    required String serviceId,
    required String pinCode,
    required String availableSlot,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/waitlist/trigger-matching',
        body: {
          'serviceId': serviceId,
          'pinCode': pinCode,
          'availableSlot': availableSlot,
        },
      );
      if (res != null && res['success'] == true) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: triggerWaitlistMatching failed: $e');
    }
    return null;
  }

  // Step 81: Intelligent Dispatch & Workforce Optimization
  Future<List<Map<String, dynamic>>> fetchIntelligentDispatchRecommendations({
    String? status,
    String? jobId,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      if (jobId != null && jobId.isNotEmpty) {
        queryParams.add('jobId=${Uri.encodeComponent(jobId)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/dispatch/recommendations$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchIntelligentDispatchRecommendations failed: $e',
      );
    }
    return [];
  }

  Future<bool> processDispatchRecommendation(
    String recommendationId, {
    required String action,
    String? overrideWorkerId,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/dispatch/recommendations/$recommendationId/process',
        body: {
          'action': action,
          'overrideWorkerId': ?overrideWorkerId,
          'reason': ?reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: processDispatchRecommendation failed: $e');
      return false;
    }
  }

  // Step 82: Customer Safety & SOS Center
  Future<List<Map<String, dynamic>>> fetchSosIncidents({
    String? status,
    String? severity,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      if (severity != null && severity.isNotEmpty) {
        queryParams.add('severity=${Uri.encodeComponent(severity)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/safety/sos-incidents$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSosIncidents failed: $e');
    }
    return [];
  }

  Future<bool> createSosIncident({
    required String bookingId,
    required String customerId,
    String? workerId,
    required String triggerType,
    required String severity,
    String? details,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/safety/sos-incidents',
        body: {
          'bookingId': bookingId,
          'customerId': customerId,
          'workerId': ?workerId,
          'triggerType': triggerType,
          'severity': severity,
          'details': ?details,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createSosIncident failed: $e');
      return false;
    }
  }

  Future<bool> updateSosIncidentStatus(
    String incidentId, {
    required String status,
    String? resolutionNotes,
    String? assignedAgentId,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/safety/sos-incidents/$incidentId/status',
        body: {
          'status': status,
          'resolutionNotes': ?resolutionNotes,
          'assignedAgentId': ?assignedAgentId,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateSosIncidentStatus failed: $e');
      return false;
    }
  }

  // Step 83: Omnichannel Communication Platform
  Future<List<Map<String, dynamic>>> fetchOmnichannelMessages({
    String? channel,
    String? recipientId,
  }) async {
    try {
      final queryParams = <String>[];
      if (channel != null && channel.isNotEmpty) {
        queryParams.add('channel=${Uri.encodeComponent(channel)}');
      }
      if (recipientId != null && recipientId.isNotEmpty) {
        queryParams.add('recipientId=${Uri.encodeComponent(recipientId)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/communication/messages$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOmnichannelMessages failed: $e');
    }
    return [];
  }

  Future<bool> sendOmnichannelMessage({
    required String recipientId,
    required String channel,
    required String messageBody,
    String? templateId,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/communication/messages',
        body: {
          'recipientId': recipientId,
          'channel': channel,
          'messageBody': messageBody,
          'templateId': ?templateId,
          'metadata': ?metadata,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: sendOmnichannelMessage failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCommunicationProviderHealth() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/communication/providers',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCommunicationProviderHealth failed: $e',
      );
    }
    return [];
  }

  // Step 84: Financial Operations & Settlement Platform
  Future<List<Map<String, dynamic>>> fetchFinancialLedgerEntries({
    String? entryType,
    String? entityId,
  }) async {
    try {
      final queryParams = <String>[];
      if (entryType != null && entryType.isNotEmpty) {
        queryParams.add('entryType=${Uri.encodeComponent(entryType)}');
      }
      if (entityId != null && entityId.isNotEmpty) {
        queryParams.add('entityId=${Uri.encodeComponent(entityId)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/financial/ledger$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFinancialLedgerEntries failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchSettlementCycles({
    String? status,
    String? workerId,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      if (workerId != null && workerId.isNotEmpty) {
        queryParams.add('workerId=${Uri.encodeComponent(workerId)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/financial/settlement-cycles$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSettlementCycles failed: $e');
    }
    return [];
  }

  Future<bool> approveSettlementCycle(String cycleId, {String? notes}) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/financial/settlement-cycles/$cycleId/approve',
        body: {'notes': ?notes},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: approveSettlementCycle failed: $e');
      return false;
    }
  }

  // Step 85: Enterprise & B2B Operations Platform
  Future<List<Map<String, dynamic>>> fetchEnterpriseOrganizations({
    String? status,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/enterprise/organizations$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchEnterpriseOrganizations failed: $e');
    }
    return [];
  }

  Future<bool> createEnterpriseOrganization({
    required String name,
    required String companyRegistrationNumber,
    required String contactEmail,
    String? contractType,
    double creditLimitRupees = 0.0,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/enterprise/organizations',
        body: {
          'name': name,
          'companyRegistrationNumber': companyRegistrationNumber,
          'contactEmail': contactEmail,
          'contractType': ?contractType,
          'creditLimitRupees': creditLimitRupees,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createEnterpriseOrganization failed: $e');
      return false;
    }
  }

  Future<bool> createEnterpriseBranch(
    String orgId, {
    required String branchName,
    required String city,
    required String pinCode,
    String? address,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/enterprise/organizations/$orgId/branches',
        body: {
          'branchName': branchName,
          'city': city,
          'pinCode': pinCode,
          'address': ?address,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createEnterpriseBranch failed: $e');
      return false;
    }
  }

  // Step 86: Platform Intelligence & Decision Engine
  Future<List<Map<String, dynamic>>> fetchPlatformOperationalSignals({
    String? metricName,
    String? severity,
  }) async {
    try {
      final queryParams = <String>[];
      if (metricName != null && metricName.isNotEmpty) {
        queryParams.add('metricName=${Uri.encodeComponent(metricName)}');
      }
      if (severity != null && severity.isNotEmpty) {
        queryParams.add('severity=${Uri.encodeComponent(severity)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/intelligence/signals$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPlatformOperationalSignals failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchDecisionRecommendations({
    String? domain,
    String? status,
  }) async {
    try {
      final queryParams = <String>[];
      if (domain != null && domain.isNotEmpty) {
        queryParams.add('domain=${Uri.encodeComponent(domain)}');
      }
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/intelligence/recommendations$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDecisionRecommendations failed: $e');
    }
    return [];
  }

  Future<bool> executeDecisionRecommendation(
    String recommendationId, {
    String? comments,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/intelligence/recommendations/$recommendationId/execute',
        body: {'comments': ?comments},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeDecisionRecommendation failed: $e');
      return false;
    }
  }

  // Step 87: Worker Asset & Equipment Management System
  Future<List<Map<String, dynamic>>> fetchWorkerAssets({
    String? status,
    String? workerId,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) {
        queryParams.add('status=${Uri.encodeComponent(status)}');
      }
      if (workerId != null && workerId.isNotEmpty) {
        queryParams.add('workerId=${Uri.encodeComponent(workerId)}');
      }
      final qStr = queryParams.isNotEmpty ? '?${queryParams.join("&")}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-assets$qStr',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerAssets failed: $e');
    }
    return [];
  }

  Future<bool> createWorkerAsset({
    required String assetName,
    required String assetType,
    String? serialNumber,
    double estimatedValueRupees = 0.0,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-assets',
        body: {
          'assetName': assetName,
          'assetType': assetType,
          'serialNumber': ?serialNumber,
          'estimatedValueRupees': estimatedValueRupees,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createWorkerAsset failed: $e');
      return false;
    }
  }

  Future<bool> assignWorkerAsset(
    String assetId, {
    required String workerId,
    String? notes,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-assets/$assetId/assign',
        body: {'workerId': workerId, 'notes': ?notes},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: assignWorkerAsset failed: $e');
      return false;
    }
  }

  // Additional Admin Repository Methods for Slot, AMC, Tax, Trust, Search, Bundles, Releases
  Future<List<Map<String, dynamic>>> fetchSlotCapacities({
    String? city,
    String? serviceCategory,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/slots/capacities',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSlotCapacities failed: $e');
    }
    return [];
  }

  Future<bool> createSlotCapacity({
    String? city,
    String? serviceCategory,
    String? timeSlot,
    int? maxBookings,
    String? date,
    String? slotTime,
    int? maxCapacity,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/slots/capacities',
        body: {
          'city': ?city,
          'serviceCategory': ?serviceCategory,
          'timeSlot': ?timeSlot,
          'maxBookings': ?maxBookings,
          'date': ?date,
          'slotTime': ?slotTime,
          'maxCapacity': ?maxCapacity,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createSlotCapacity failed: $e');
      return false;
    }
  }

  Future<bool> createBlackoutDate({
    String? city,
    String? date,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/slots/blackout-dates',
        body: {
          'city': ?city,
          'date': ?date,
          'reason': ?reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createBlackoutDate failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchAmcPlans() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/amc/plans',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAmcPlans failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchAmcSubscriptions({
    String? search,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/amc/subscriptions',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAmcSubscriptions failed: $e');
    }
    return [];
  }

  Future<bool> createAmcPlan({
    required String name,
    String? serviceCategory,
    int? totalVisits,
    double? priceRupees,
    num? pricePaise,
    int? includedVisits,
    int? durationMonths,
    List<String>? eligibleServices,
    String? description,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/amc/plans',
        body: {
          'name': name,
          'serviceCategory': ?serviceCategory,
          'totalVisits': ?totalVisits,
          'priceRupees': ?priceRupees,
          'pricePaise': ?pricePaise,
          'includedVisits': ?includedVisits,
          'durationMonths': ?durationMonths,
          'eligibleServices': ?eligibleServices,
          'description': ?description,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createAmcPlan failed: $e');
      return false;
    }
  }

  Future<bool> redeemAmcVisit(
    String subscriptionId, {
    String? bookingId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/amc/subscriptions/$subscriptionId/redeem-visit',
        body: {'bookingId': ?bookingId},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: redeemAmcVisit failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchTaxDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/tax/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchTaxLedger({
    String? taxType,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/tax/ledger',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxLedger failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchTaxExceptions() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/tax/exceptions',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTaxExceptions failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchTrustDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/trust/dashboard',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTrustDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchTrustProfiles({
    String? userType,
    String? verificationStatus,
    String? search,
    String? entityType,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/trust/profiles',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTrustProfiles failed: $e');
    }
    return [];
  }

  Future<bool> updatePlatformTrustProfile(
    String id, {
    required String verificationStatus,
    String? notes,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/trust/profiles/$id',
        body: {
          'verificationStatus': verificationStatus,
          'notes': ?notes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updatePlatformTrustProfile failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchSearchAnalytics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/search/analytics',
      );
      if (res != null && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSearchAnalytics failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchSearchSynonyms() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/search/synonyms',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSearchSynonyms failed: $e');
    }
    return [];
  }

  Future<bool> createSearchSynonym({
    required String term,
    required List<String> synonyms,
    bool? isBidirectional,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/search/synonyms',
        body: {
          'term': term,
          'synonyms': synonyms,
          'isBidirectional': ?isBidirectional,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createSearchSynonym failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchServiceBundles({
    String? city,
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/service-bundles',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchServiceBundles failed: $e');
    }
    return [];
  }

  Future<bool> createServiceBundle({
    String? name,
    List<String>? serviceIds,
    double? bundlePriceRupees,
    String? description,
    String? bannerUrl,
    bool? isActive,
    String? bundleName,
    String? serviceCategory,
    double? originalPriceRupees,
    double? discountPercentage,
    int? validDays,
    String? title,
    double? bundlePrice,
    int? validityDays,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/service-bundles',
        body: {
          'name': ?name,
          'serviceIds': ?serviceIds,
          'bundlePriceRupees': ?bundlePriceRupees,
          'description': ?description,
          'bannerUrl': ?bannerUrl,
          'isActive': ?isActive,
          'bundleName': ?bundleName,
          'serviceCategory': ?serviceCategory,
          'originalPriceRupees': ?originalPriceRupees,
          'discountPercentage': ?discountPercentage,
          'validDays': ?validDays,
          'title': ?title,
          'bundlePrice': ?bundlePrice,
          'validityDays': ?validityDays,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createServiceBundle failed: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchReleases({
    String? status,
    String? environment,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/releases',
      );
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReleases failed: $e');
    }
    return [];
  }

  Future<bool> createReleaseRecord({
    required String version,
    required String environment,
    String? appComponent,
    String? changeRef,
    String? notes,
    String? changelog,
    String? gitCommitHash,
    String? rolloutStrategy,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/releases',
        body: {
          'version': version,
          'environment': environment,
          'appComponent': ?appComponent,
          'changeRef': ?changeRef,
          'notes': ?notes,
          'changelog': ?changelog,
          'gitCommitHash': ?gitCommitHash,
          'rolloutStrategy': ?rolloutStrategy,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createReleaseRecord failed: $e');
      return false;
    }
  }

  Future<bool> processReleaseApproval(
    String releaseId, {
    required String approvalStatus,
    String? notes,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/releases/$releaseId/approval',
        body: {
          'approvalStatus': approvalStatus,
          'notes': ?notes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: processReleaseApproval failed: $e');
      return false;
    }
  }

  Future<bool> updateReleaseStatus(
    String releaseId, {
    required String status,
    String? notes,
    String? rollbackReference,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/releases/$releaseId/status',
        body: {
          'status': status,
          'notes': ?notes,
          'rollbackReference': ?rollbackReference,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateReleaseStatus failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchReferralConfig() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/referrals/config',
      );
      if (res != null && res['success'] == true && res['data'] != null) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReferralConfig failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchReferralAnalytics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/referrals/analytics',
      );
      if (res != null && res['success'] == true && res['data'] != null) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReferralAnalytics failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchReferralsList({
    String? search,
    String? status,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (search != null && search.isNotEmpty) queryParams['search'] = search;
      if (status != null && status.isNotEmpty) queryParams['status'] = status;
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/api/v1/admin/referrals',
      ).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
      final res = await ApiClient().get(uri.toString());
      if (res != null && res['success'] == true && res['data'] != null) {
        return (res['data'] as List)
            .map((e) => e as Map<String, dynamic>)
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReferralsList failed: $e');
    }
    return [];
  }

  Future<bool> updateReferralConfig(Map<String, dynamic> config) async {
    try {
      final res = await ApiClient().put(
        '${ApiConfig.baseUrl}/api/v1/admin/referrals/config',
        body: config,
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateReferralConfig failed: $e');
      return false;
    }
  }

  Future<bool> flagReferralAbuse(String referralId, String reason) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/referrals/$referralId/flag-abuse',
        body: {'reason': reason},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: flagReferralAbuse failed: $e');
      return false;
    }
  }

  // --- AI Copilot ---
  Future<List<Map<String, dynamic>>> fetchAiCopilotHistory() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/ai-copilot/history',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAiCopilotHistory failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> queryAiCopilot({
    String? prompt,
    String? query,
    Map<String, dynamic>? contextData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/ai-copilot/query',
        body: {
          'query': prompt ?? query,
          'contextData': ?contextData,
        },
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: queryAiCopilot failed: $e');
    }
    return null;
  }

  Future<bool> executeAiCopilotAction({
    String? actionId,
    String? actionType,
    Map<String, dynamic>? actionPayload,
    Map<String, dynamic>? payload,
    bool? confirmationConfirmed,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/ai-copilot/actions/${actionId ?? actionType}/execute',
        body: actionPayload ?? payload ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: executeAiCopilotAction failed: $e');
      return false;
    }
  }

  // --- API Partner Portal ---
  Future<List<Map<String, dynamic>>> fetchApiApplications({
    String? search,
    String? environment,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/api-portal/applications',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchApiApplications failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createApiApplication({
    String? clientName,
    String? owner,
    String? environment,
    List<String>? scopes,
    int? rateLimitRpm,
    String? webhookUrl,
    Map<String, dynamic>? data,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/api-portal/applications',
        body: {
          'clientName': ?clientName,
          'owner': ?owner,
          'environment': ?environment,
          'scopes': ?scopes,
          'rateLimitRpm': ?rateLimitRpm,
          'webhookUrl': ?webhookUrl,
        },
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: createApiApplication failed: $e');
    }
    return null;
  }

  Future<dynamic> rotateApiKey(String appId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/api-portal/applications/$appId/rotate-key',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: rotateApiKey failed: $e');
      return false;
    }
  }

  Future<bool> revokeApiKey(String appId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/api-portal/applications/$appId/revoke',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: revokeApiKey failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> verifyApiWebhook(
    String appId, {
    String? webhookUrl,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/api-portal/applications/$appId/verify-webhook',
        body: {'webhookUrl': webhookUrl},
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: verifyApiWebhook failed: $e');
    }
    return null;
  }

  // --- Consent & Communication Preferences ---
  Future<List<Map<String, dynamic>>> fetchConsentPreferences({
    String? search,
    String? channel,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/consent-preferences',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchConsentPreferences failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> checkCommunicationInterception(
    String userId,
    String channel, [
    dynamic extra,
  ]) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/consent-preferences/check-interception',
        body: {'userId': userId, 'channel': channel},
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: checkCommunicationInterception failed: $e');
    }
    return null;
  }

  Future<bool> updateConsentPreferences(
    String customerId, {
    bool? sms,
    bool? whatsapp,
    bool? email,
    bool? push,
    bool? marketingOptIn,
  }) async {
    try {
      final res = await ApiClient().put(
        '${ApiConfig.baseUrl}/api/v1/admin/consent-preferences/$customerId',
        body: {
          'sms': ?sms,
          'whatsapp': ?whatsapp,
          'email': ?email,
          'push': ?push,
          'marketingOptIn': ?marketingOptIn,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateConsentPreferences failed: $e');
      return false;
    }
  }

  // --- Contracts ---
  Future<List<Map<String, dynamic>>> fetchContracts({
    String? search,
    String? status,
    String? contractType,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchContracts failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchContractAlerts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/alerts',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchContractAlerts failed: $e');
    }
    return [];
  }

  Future<bool> sendContractRenewalReminder(String contractId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/$contractId/send-reminder',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: sendContractRenewalReminder failed: $e');
      return false;
    }
  }

  Future<bool> createContract({
    String? title,
    String? contractType,
    String? entityName,
    String? partyRegistrationNo,
    String? partyContactEmail,
    String? partyContactPhone,
    String? startDate,
    String? endDate,
    String? termsSummary,
    String? documentRef,
    String? linkedEntityType,
    String? linkedEntityId,
    Map<String, dynamic>? data,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts',
        body: data ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createContract failed: $e');
      return false;
    }
  }

  Future<bool> createContractVersion(
    String contractId, {
    String? termsSummary,
    String? documentRef,
    String? changeReason,
    Map<String, dynamic>? versionData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/$contractId/versions',
        body: versionData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createContractVersion failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchContractDetail(String contractId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/$contractId',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchContractDetail failed: $e');
    }
    return null;
  }

  Future<bool> processContractApproval(
    String contractId, {
    String? action,
    String? approvalStatus,
    String? notes,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/$contractId/approval',
        body: {
          'action': action ?? approvalStatus,
          'notes': ?notes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: processContractApproval failed: $e');
      return false;
    }
  }

  Future<bool> updateContractStatus(
    String contractId, {
    required String status,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/contracts/$contractId/status',
        body: {'status': status, 'reason': ?reason},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateContractStatus failed: $e');
      return false;
    }
  }

  // --- Cost Planning & Operating Budgets ---
  Future<List<Map<String, dynamic>>> fetchOperatingBudgets({
    String? city,
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/operating-budgets',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOperatingBudgets failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchCostVariance() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/operating-budgets/variance',
      );
      if (res != null) {
        if (res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
        if (res['data'] is List) return {'items': (res['data'] as List).cast<Map<String, dynamic>>()};
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCostVariance failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchCostAlerts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/operating-budgets/alerts',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCostAlerts failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> simulateCostScenario({
    String? scenarioName,
    double? demandIncreasePct,
    double? incentiveIncreasePct,
    double? procurementIncreasePct,
    Map<String, dynamic>? params,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/operating-budgets/simulate',
        body: params ?? {},
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: simulateCostScenario failed: $e');
    }
    return null;
  }

  Future<bool> createOperatingBudget({
    String? branchId,
    String? city,
    String? category,
    num? allocatedRupees,
    String? notes,
    Map<String, dynamic>? budgetData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/operating-budgets',
        body:
            budgetData ??
            {
              'branchId': ?branchId,
              'city': ?city,
              'category': ?category,
              'allocatedRupees': ?allocatedRupees,
              'notes': ?notes,
            },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createOperatingBudget failed: $e');
      return false;
    }
  }

  // --- Customer Feedback Intelligence ---
  Future<Map<String, dynamic>?> fetchFeedbackIntelligence({
    String? search,
    String? sentiment,
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-feedback',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFeedbackIntelligence failed: $e');
    }
    return null;
  }

  Future<bool> updateFeedbackStatus(
    String feedbackId, {
    required String status,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-feedback/$feedbackId/status',
        body: {'status': status},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateFeedbackStatus failed: $e');
      return false;
    }
  }

  // --- Data Pipeline ---
  Future<List<Map<String, dynamic>>> fetchDataPipelines({
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/data-pipelines',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDataPipelines failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchDataPipelineReconciliation() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/data-pipelines/reconciliation',
      );
      if (res != null) {
        if (res['data'] is Map) return (res['data'] as Map).cast<String, dynamic>();
        if (res['data'] is List) return {'entities': (res['data'] as List).cast<Map<String, dynamic>>()};
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDataPipelineReconciliation failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchDataPipelineAlerts() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/data-pipelines/alerts',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDataPipelineAlerts failed: $e');
    }
    return [];
  }

  Future<bool> triggerDataPipeline(String pipelineId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/data-pipelines/$pipelineId/trigger',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: triggerDataPipeline failed: $e');
      return false;
    }
  }

  Future<bool> toggleDataPipelineStatus(
    String pipelineId,
    dynamic isActiveOrStatus,
  ) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/data-pipelines/$pipelineId/toggle',
        body: {'isActive': isActiveOrStatus},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: toggleDataPipelineStatus failed: $e');
      return false;
    }
  }

  // --- Demand / Supply Intelligence ---
  Future<Map<String, dynamic>?> fetchMarketplaceIntelligence({
    String? city,
    String? serviceCategory,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/demand-supply/intelligence',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchMarketplaceIntelligence failed: $e');
    }
    return null;
  }

  // --- Fraud Case Management ---
  Future<Map<String, dynamic>?> fetchFraudCases({
    String? search,
    String? status,
    String? riskSeverity,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/fraud-cases',
      );
      if (res != null && res['data'] != null) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFraudCases failed: $e');
    }
    return null;
  }

  Future<bool> createFraudCase({
    String? sourceEvent,
    String? entityType,
    String? entityId,
    String? entityName,
    String? riskSeverity,
    String? evidenceSummary,
    String? detectionReason,
    Map<String, dynamic>? caseData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/fraud-cases',
        body: caseData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createFraudCase failed: $e');
      return false;
    }
  }

  Future<bool> updateFraudCase(
    String caseId, {
    String? status,
    String? assignedInvestigator,
    String? internalNotes,
    Map<String, dynamic>? updates,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/fraud-cases/$caseId',
        body: updates ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateFraudCase failed: $e');
      return false;
    }
  }

  // --- Incident Response ---
  Future<List<Map<String, dynamic>>> fetchIncidentsList({
    String? severity,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIncidentsList failed: $e');
    }
    return [];
  }

  Future<bool> createIncidentRecord({
    String? title,
    String? description,
    String? severity,
    String? customerImpact,
    Map<String, dynamic>? incData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents',
        body: incData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createIncidentRecord failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchIncidentDetail(String incidentId) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents/$incidentId',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIncidentDetail failed: $e');
    }
    return null;
  }

  Future<bool> addIncidentTimelineNote(
    String incidentId, {
    String? note,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents/$incidentId/notes',
        body: {'note': note},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addIncidentTimelineNote failed: $e');
      return false;
    }
  }

  Future<bool> publishIncidentCommunication(
    String incidentId, {
    String? message,
    Map<String, dynamic>? commData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents/$incidentId/communications',
        body: commData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: publishIncidentCommunication failed: $e');
      return false;
    }
  }

  Future<bool> submitIncidentPostmortem(
    String incidentId, {
    String? rootCause,
    String? impactSummary,
    Map<String, dynamic>? postmortemData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/incidents/$incidentId/postmortem',
        body: postmortemData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: submitIncidentPostmortem failed: $e');
      return false;
    }
  }

  // --- Invoices ---
  Future<Map<String, dynamic>?> fetchInvoices({
    String? search,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/invoices',
      );
      if (res != null && res['data'] != null) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchInvoices failed: $e');
    }
    return null;
  }

  Future<bool> createInvoiceCorrection(
    String invoiceId, {
    String? reason,
    String? correctionType,
    int? adjustedTotalPaise,
    Map<String, dynamic>? data,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/invoices/$invoiceId/corrections',
        body:
            data ??
            {
              'reason': ?reason,
              'correctionType': ?correctionType,
              'adjustedTotalPaise': ?adjustedTotalPaise,
            },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createInvoiceCorrection failed: $e');
      return false;
    }
  }

  Future<dynamic> generateInvoicePdf(String invoiceId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/invoices/$invoiceId/pdf',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: generateInvoicePdf failed: $e');
      return false;
    }
  }

  // --- Localization & Accessibility ---
  Future<Map<String, dynamic>?> fetchLocalizationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLocalizationDashboard failed: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchLocales() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/locales',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLocales failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchTranslationKeys({
    String? locale,
    String? search,
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/keys',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchTranslationKeys failed: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchMissingTranslations({
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/missing',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchMissingTranslations failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchAccessibilityConfig() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/accessibility',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAccessibilityConfig failed: $e');
    }
    return null;
  }

  Future<bool> addOrUpdateLocale({
    String? code,
    String? name,
    bool? isDefault,
    bool? isActive,
    String? direction,
    Map<String, dynamic>? localeData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/locales',
        body: localeData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addOrUpdateLocale failed: $e');
      return false;
    }
  }

  Future<bool> addOrUpdateTranslationKey({
    String? key,
    String? category,
    String? defaultText,
    Map<String, String>? translations,
    String? description,
    Map<String, dynamic>? keyData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/keys',
        body: keyData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: addOrUpdateTranslationKey failed: $e');
      return false;
    }
  }

  Future<bool> updateAccessibilityConfig({
    double? maxFontScale,
    bool? highContrastDefault,
    bool? screenReaderAriaEnabled,
    bool? voiceGuidanceSupported,
    Map<String, dynamic>? config,
  }) async {
    try {
      final res = await ApiClient().put(
        '${ApiConfig.baseUrl}/api/v1/admin/localization/accessibility',
        body: config ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateAccessibilityConfig failed: $e');
      return false;
    }
  }

  // --- Notification Reliability ---
  Future<Map<String, dynamic>?> fetchNotificationReliabilityMetrics() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/notifications/reliability',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchNotificationReliabilityMetrics failed: $e',
      );
    }
    return null;
  }

  Future<bool> retryNotificationDelivery(String notificationId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/notifications/$notificationId/retry',
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: retryNotificationDelivery failed: $e');
      return false;
    }
  }

  // --- Platform Rules Studio ---
  Future<List<Map<String, dynamic>>> fetchPlatformRules({
    String? category,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-rules',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPlatformRules failed: $e');
    }
    return [];
  }

  Future<bool> createPlatformRule({
    String? ruleName,
    String? category,
    String? conditionJson,
    String? valueJson,
    int? priority,
    Map<String, dynamic>? ruleData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-rules',
        body: ruleData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createPlatformRule failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> testPlatformRule({
    String? conditionJson,
    Map<String, dynamic>? sampleContext,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-rules/test',
        body: sampleContext ?? {},
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: testPlatformRule failed: $e');
    }
    return null;
  }

  Future<bool> processPlatformRuleApproval(
    String ruleId, {
    String? action,
    String? approvalStatus,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-rules/$ruleId/approval',
        body: {'action': action ?? approvalStatus},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: processPlatformRuleApproval failed: $e');
      return false;
    }
  }

  // --- Platform Status & Availability ---
  Future<List<Map<String, dynamic>>> fetchPlatformStatus({
    String? city,
    String? status,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-status',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPlatformStatus failed: $e');
    }
    return [];
  }

  Future<bool> overridePlatformStatus(
    String component, {
    required String status,
    String? availabilityReason,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/platform-status/override',
        body: {
          'component': component,
          'status': status,
          'reason': availabilityReason ?? reason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: overridePlatformStatus failed: $e');
      return false;
    }
  }

  // --- Privacy & DSR ---
  Future<List<Map<String, dynamic>>> fetchPrivacyRequests({
    String? search,
    String? status,
    String? requestType,
  }) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/privacy-requests',
      );
      if (res != null && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPrivacyRequests failed: $e');
    }
    return [];
  }

  Future<bool> createPrivacyRequest({
    String? customerId,
    String? requestType,
    String? details,
    Map<String, dynamic>? reqData,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/privacy-requests',
        body: reqData ?? {},
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: createPrivacyRequest failed: $e');
      return false;
    }
  }

  Future<bool> updatePrivacyRequestStatus(
    String reqId, {
    required String status,
    String? adminNotes,
  }) async {
    try {
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/privacy-requests/$reqId/status',
        body: {
          'status': status,
          'adminNotes': ?adminNotes,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updatePrivacyRequestStatus failed: $e');
      return false;
    }
  }

  Future<bool> togglePrivacyLegalHold(
    String reqId, {
    required bool legalHold,
    String? legalHoldReason,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/privacy-requests/$reqId/legal-hold',
        body: {
          'legalHold': legalHold,
          'legalHoldReason': ?legalHoldReason,
        },
      );
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: togglePrivacyLegalHold failed: $e');
      return false;
    }
  }

  // --- Recovery Context ---
  Future<Map<String, dynamic>?> fetchCustomerRecoveryContext(
    String customerId,
  ) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-recovery/$customerId',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCustomerRecoveryContext failed: $e');
    }
    return null;
  }

  // --- Production Launch & Hardening Systems ---
  Future<Map<String, dynamic>?> fetchEnvironmentSecretsHealth() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/environment-secrets/health',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchEnvironmentSecretsHealth failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchDatabaseMigrationHealth() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/database-migration/health',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDatabaseMigrationHealth failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchBackupRestoreDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/backup-restore/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBackupRestoreDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> triggerRestoreDrill(
    String sourceBackupId,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/backup-restore/trigger-drill',
        body: {'sourceBackupId': sourceBackupId},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: triggerRestoreDrill failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>?> fetchLoadTestingDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/load-testing/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLoadTestingDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> runLoadTestScenario(String scenarioId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/load-testing/run-scenario',
        body: {'scenarioId': scenarioId},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runLoadTestScenario failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>?> fetchSecurityAuditComplianceDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/security-compliance/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchSecurityAuditComplianceDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>> resolveSecurityFinding(String findingId) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/security-compliance/resolve-finding',
        body: {'findingId': findingId},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: resolveSecurityFinding failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>?> fetchDomainSslGatewayDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/domain-ssl-gateway/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDomainSslGatewayDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchReleaseValidationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/release-validation/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchReleaseValidationDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchIncidentAlertDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/incident-alert/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchIncidentAlertDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchProductionLaunchControlDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/launch-control/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchProductionLaunchControlDashboard failed: $e',
      );
    }
    return null;
  }

  // --- Growth & Launch Platforms ---
  Future<Map<String, dynamic>?> fetchLegalRegulatoryLaunchDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/legal-regulatory-launch/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchLegalRegulatoryLaunchDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchMobileAppStoreReleaseDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/mobile-appstore-release/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchMobileAppStoreReleaseDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchProviderActivationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/provider-activation/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchProviderActivationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchOnboardingOptimizationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/onboarding-optimization/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchOnboardingOptimizationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchUnitEconomicsDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/unit-economics/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchUnitEconomicsDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchLaunchCityCommandDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/launch-city-command/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchLaunchCityCommandDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?>
  fetchCustomerChurnIntelligenceDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-churn/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCustomerChurnIntelligenceDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?>
  fetchWorkerRetentionPerformanceDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-retention/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchWorkerRetentionPerformanceDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchSelfServiceAutomationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/self-service-automation/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchSelfServiceAutomationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?>
  fetchMarketingAttributionGrowthDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/marketing-attribution/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchMarketingAttributionGrowthDashboard failed: $e',
      );
    }
    return null;
  }

  // 1. Customer Acquisition Engine
  Future<Map<String, dynamic>?> fetchCustomerAcquisitionDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-acquisition/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCustomerAcquisitionDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> createAcquisitionCampaign(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-acquisition/campaigns',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: createAcquisitionCampaign failed: $e');
    }
    return null;
  }

  // 2. Customer Lifecycle Automation
  Future<Map<String, dynamic>?> fetchCustomerLifecycleDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-lifecycle/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCustomerLifecycleDashboard failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> triggerLifecycleAction(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-lifecycle/actions',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: triggerLifecycleAction failed: $e');
    }
    return null;
  }

  // 3. Worker Supply Acquisition & Expansion
  Future<Map<String, dynamic>?> fetchWorkerSupplyAcquisitionDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-supply-acquisition/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchWorkerSupplyAcquisitionDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> createSupplyExpansionPlan(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-supply-acquisition/expansion-plans',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: createSupplyExpansionPlan failed: $e');
    }
    return null;
  }

  // 4. Pricing & Promotion Optimization
  Future<Map<String, dynamic>?>
  fetchPricingPromotionOptimizationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/pricing-promotion-optimization/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchPricingPromotionOptimizationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> createPriceExperiment(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/pricing-promotion-optimization/experiments',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: createPriceExperiment failed: $e');
    }
    return null;
  }

  // 5. Customer Wallet & Stored Value Ledger
  Future<Map<String, dynamic>?> fetchCustomerWalletLedgerDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-wallet/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCustomerWalletLedgerDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> recordWalletTransaction(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/customer-wallet/transactions',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: recordWalletTransaction failed: $e');
    }
    return null;
  }

  // 6. Worker Earnings & Incentive Optimization
  Future<Map<String, dynamic>?> fetchWorkerEarningsIncentiveDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-earnings-incentive/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchWorkerEarningsIncentiveDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> upsertIncentiveProgram(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/worker-earnings-incentive/programs',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: upsertIncentiveProgram failed: $e');
    }
    return null;
  }

  // 7. Customer Service Quality Assurance
  Future<Map<String, dynamic>?> fetchServiceQualityAssuranceDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/service-quality-assurance/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchServiceQualityAssuranceDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> createQualityAudit(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/service-quality-assurance/audits',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: createQualityAudit failed: $e');
    }
    return null;
  }

  // 8. Membership & Benefits Optimization
  Future<Map<String, dynamic>?>
  fetchMembershipBenefitsOptimizationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/membership-benefits-optimization/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchMembershipBenefitsOptimizationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateBenefitEligibility(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/membership-benefits-optimization/eligibility',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: updateBenefitEligibility failed: $e');
    }
    return null;
  }

  // 9. Marketplace Capacity & Launch Simulation
  Future<Map<String, dynamic>?>
  fetchMarketplaceCapacitySimulationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/marketplace-capacity-simulation/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchMarketplaceCapacitySimulationDashboard failed: $e',
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> runCapacitySimulation(
    Map<String, dynamic> payload,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/marketplace-capacity-simulation/scenarios',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: runCapacitySimulation failed: $e');
    }
    return null;
  }

  // 10. Executive Business Command & KPI Center
  Future<Map<String, dynamic>?> getExecutiveKpiDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/dashboard',
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: getExecutiveKpiDashboard failed: $e');
    }
    return null;
  }

  Future<List<dynamic>> getKpiTargets() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/targets',
      );
      if (res != null && res['data'] is List) {
        return res['data'] as List<dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: getKpiTargets failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> upsertKpiTarget({
    required String kpiKey,
    required String name,
    required String category,
    required String period,
    required double targetValue,
    required double warningThreshold,
    required double criticalThreshold,
    required String unit,
  }) async {
    try {
      final payload = {
        'kpiKey': kpiKey,
        'name': name,
        'category': category,
        'period': period,
        'targetValue': targetValue,
        'warningThreshold': warningThreshold,
        'criticalThreshold': criticalThreshold,
        'unit': unit,
      };
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/executive-kpis/targets',
        body: payload,
      );
      if (res != null && res['data'] is Map) {
        return (res['data'] as Map).cast<String, dynamic>();
      }
    } catch (e) {
      debugPrint('AdminRepository: upsertKpiTarget failed: $e');
    }
    return null;
  }

  // Systems 38-47: Production Operations Centers
  Future<Map<String, dynamic>> fetchDataMigrationSeedingDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/data-migration/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchDataMigrationSeedingDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runDryRunValidation(String seedName) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/data-migration/dry-run',
        body: {'seedName': seedName},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runDryRunValidation failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchDatabasePerformanceDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/db-performance/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchDatabasePerformanceDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchApiTrafficRateLimitDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/api-traffic/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchApiTrafficRateLimitDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchDataQualityIntegrityDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/data-quality/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchDataQualityIntegrityDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runDataIntegrityValidation(
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/data-quality/validate',
        body: {'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runDataIntegrityValidation failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchCacheQueueManagementDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/cache-queue/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCacheQueueManagementDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> purgeDeadLetterQueue(
    String queueName,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/cache-queue/purge-dlq',
        body: {'queueName': queueName, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: purgeDeadLetterQueue failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>>
  fetchApiVersioningCompatibilityDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/api-versioning/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchApiVersioningCompatibilityDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchSearchPerformanceIndexDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/search-performance/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchSearchPerformanceIndexDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> triggerSearchIndexRebuild(
    String indexName,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/search-performance/rebuild-index',
        body: {'indexName': indexName, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: triggerSearchIndexRebuild failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchFileSecurityScanningDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/file-security/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchFileSecurityScanningDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> quarantineFile(
    String fileId,
    String reason,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/file-security/quarantine',
        body: {
          'fileId': fileId,
          'reason': reason,
          'authorizedBy': authorizedBy,
        },
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: quarantineFile failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchAuditLogIntegrityDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/audit-integrity/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: fetchAuditLogIntegrityDashboard failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> verifyAuditLogIntegrityChain(
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/audit-integrity/verify-chain',
        body: {'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: verifyAuditLogIntegrityChain failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchCloudCostOptimizationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/cloud-cost/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCloudCostOptimizationDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> dismissCostOptimizationRecommendation(
    String recommendationId,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/cloud-cost/dismiss-recommendation',
        body: {
          'recommendationId': recommendationId,
          'authorizedBy': authorizedBy,
        },
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: dismissCostOptimizationRecommendation failed: $e',
      );
    }
    return {'success': false};
  }

  // Systems 48-57: Production Activation & Go-Live Centers
  Future<Map<String, dynamic>>
  fetchProductionServerDeploymentDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/server-deployment/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchProductionServerDeploymentDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> validateStartupReadiness() async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/server-deployment/validate-startup',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: validateStartupReadiness failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchPostgresRedisActivationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/postgres-redis/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchPostgresRedisActivationDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runInfrastructureDiagnostics(
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/postgres-redis/diagnostics',
        body: {'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runInfrastructureDiagnostics failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchPaymentActivationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/payment-activation/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: fetchPaymentActivationDashboard failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runPaymentSmokeTest(
    String testType,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/payment-activation/smoke-test',
        body: {'testType': testType, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runPaymentSmokeTest failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchCommunicationActivationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/communication-activation/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchCommunicationActivationDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> testCommunicationChannel(
    String channel,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/communication-activation/test-channel',
        body: {'channel': channel, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: testCommunicationChannel failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchMapsActivationDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/maps-activation/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: fetchMapsActivationDashboard failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> testGeocodingEndpoint(
    String addressOrCoords,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/maps-activation/test-geocoding',
        body: {
          'addressOrCoords': addressOrCoords,
          'authorizedBy': authorizedBy,
        },
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: testGeocodingEndpoint failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchDomainDnsSslGoliveDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/domain-ssl/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchDomainDnsSslGoliveDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> validateDomainCertificates(
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/domain-ssl/validate-certificates',
        body: {'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: validateDomainCertificates failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> updateStagedRolloutPercentage(
    int versionCode,
    double newPercentage,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/app-store-release/update-staged-rollout',
        body: {
          'versionCode': versionCode,
          'newPercentage': newPercentage,
          'authorizedBy': authorizedBy,
        },
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: updateStagedRolloutPercentage failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchRealDeviceSmokeTestingDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/real-device-smoke/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchRealDeviceSmokeTestingDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runAutomatedSmokeSuite(
    String targetApp,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/real-device-smoke/run-suite',
        body: {'targetApp': targetApp, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runAutomatedSmokeSuite failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchSecurityAssessmentPentestDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/security-pentest/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchSecurityAssessmentPentestDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> runSecurityAssessmentCheck(
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/security-pentest/run-check',
        body: {'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: runSecurityAssessmentCheck failed: $e');
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> fetchFirstCityGoliveCommandDashboard() async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/first-city-golive/dashboard',
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint(
        'AdminRepository: fetchFirstCityGoliveCommandDashboard failed: $e',
      );
    }
    return {'success': false};
  }

  Future<Map<String, dynamic>> authorizeCityGoLive(
    String cityName,
    String authorizedBy,
  ) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/first-city-golive/authorize',
        body: {'cityName': cityName, 'authorizedBy': authorizedBy},
      );
      if (res != null && res is Map<String, dynamic>) return res;
    } catch (e) {
      debugPrint('AdminRepository: authorizeCityGoLive failed: $e');
    }
    return {'success': false};
  }

  // ── TASK 2 & TASK 3: FEATURE FLAGS & EMERGENCY CONTROLS ─────────────────

  /// Fetch all feature flags with full admin details (GET /api/v1/admin/feature-flags)
  Future<List<Map<String, dynamic>>> fetchAdminFeatureFlags() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/feature-flags');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminFeatureFlags failed: $e');
    }
    return [];
  }

  /// Update a feature flag or emergency killswitch (PATCH /api/v1/admin/feature-flags/:key)
  Future<bool> updateFeatureFlag({
    required String key,
    required bool enabled,
    String? maintenanceMessage,
    String? restorationMessage,
  }) async {
    try {
      final body = <String, dynamic>{
        'enabled': enabled,
        'maintenanceMessage': ?maintenanceMessage,
        'restorationMessage': ?restorationMessage,
      };
      final res = await ApiClient().patch(
        '${ApiConfig.baseUrl}/api/v1/admin/feature-flags/$key',
        body: body,
      );
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateFeatureFlag failed: $e');
      return false;
    }
  }

  // ── TASK 1: ADMIN VIEW-AS PREVIEW MODE ──────────────────────────────────

  /// ValueNotifier holding active View-As preview state: { 'sessionId': ..., 'targetRole': 'CUSTOMER'|'WORKER' }
  final ValueNotifier<Map<String, dynamic>?> viewAsNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  bool get isInViewAsMode => viewAsNotifier.value != null;

  /// Starts a server-authoritative View-As session (POST /api/v1/admin/view-as/start)
  Future<Map<String, dynamic>?> startViewAs({
    required String targetRole,
    String? targetId,
  }) async {
    try {
      final res = await ApiClient().post(
        '${ApiConfig.baseUrl}/api/v1/admin/view-as/start',
        body: {
          'targetRole': targetRole,
          'targetId': ?targetId,
        },
      );
      if (res is Map<String, dynamic> && res['success'] == true && res['data'] is Map) {
        final sessionData = Map<String, dynamic>.from(res['data'] as Map);
        viewAsNotifier.value = sessionData;
        return sessionData;
      }
    } catch (e) {
      debugPrint('AdminRepository: startViewAs failed: $e');
    }
    return null;
  }

  /// Ends the active View-As session (DELETE /api/v1/admin/view-as/:sessionId)
  Future<bool> endViewAs() async {
    final session = viewAsNotifier.value;
    if (session == null) return true;
    final sessionId = session['sessionId']?.toString();
    try {
      if (sessionId != null && sessionId.isNotEmpty) {
        await ApiClient().delete('${ApiConfig.baseUrl}/api/v1/admin/view-as/$sessionId');
      }
    } catch (e) {
      debugPrint('AdminRepository: endViewAs failed: $e');
    } finally {
      viewAsNotifier.value = null;
    }
    return true;
  }

  /// Fetches safe read-only preview data for View-As Mode
  Future<Map<String, dynamic>?> fetchViewAsPreviewData(String targetRole) async {
    try {
      final res = await ApiClient().get(
        '${ApiConfig.baseUrl}/api/v1/admin/view-as/preview-data?targetRole=$targetRole',
      );
      if (res is Map<String, dynamic> && res['success'] == true && res['data'] is Map) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchViewAsPreviewData failed: $e');
    }
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // STEP 50: 5 NEW ADMIN/OPS FEATURES REPOSITORY METHODS
  // ══════════════════════════════════════════════════════════════════════════

  // 1. Live Operations Command Center
  Future<Map<String, dynamic>?> fetchOperationsCommandCenter({
    String? date,
    String? status,
    String? serviceId,
    String? area,
    String? kpi,
  }) async {
    try {
      final queryParams = <String>[];
      if (date != null && date.isNotEmpty) queryParams.add('date=$date');
      if (status != null && status.isNotEmpty) queryParams.add('status=$status');
      if (serviceId != null && serviceId.isNotEmpty) queryParams.add('serviceId=$serviceId');
      if (area != null && area.isNotEmpty) queryParams.add('area=$area');
      if (kpi != null && kpi.isNotEmpty) queryParams.add('kpi=$kpi');

      final queryStr = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';
      final res = await ApiClient().get(
        '${ApiConfig.adminOperationsCommandCenter}$queryStr',
      );
      if (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchOperationsCommandCenter failed: $e');
    }
    return null;
  }

  // 2. Dispatch / Assignment Board
  Future<Map<String, dynamic>?> fetchDispatchBoard() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminDispatchBoard);
      if (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDispatchBoard failed: $e');
    }
    return null;
  }

  Future<bool> dispatchAssignWorker({
    required String bookingId,
    required String workerId,
    String? reason,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.adminDispatchAssign,
        body: {
          'bookingId': bookingId,
          'workerId': workerId,
          'reason': ?reason,
        },
      );
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: dispatchAssignWorker failed: $e');
      return false;
    }
  }

  // 3. Dispute & Escalation Center
  Future<List<Map<String, dynamic>>> fetchDisputesQueue({
    String? status,
    String? search,
  }) async {
    try {
      final queryParams = <String>[];
      if (status != null && status.isNotEmpty) queryParams.add('status=$status');
      if (search != null && search.isNotEmpty) queryParams.add('search=$search');
      final queryStr = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final res = await ApiClient().get(
        '${ApiConfig.adminDisputesQueue}$queryStr',
      );
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchDisputesQueue failed: $e');
    }
    return [];
  }

  Future<bool> disputeAction({
    required String disputeId,
    required String action,
    String? status,
    String? internalNote,
    String? resolution,
    String? assignedStaffId,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.adminDisputeAction(disputeId),
        body: {
          'action': action,
          'status': ?status,
          'internalNote': ?internalNote,
          'resolution': ?resolution,
          'assignedStaffId': ?assignedStaffId,
        },
      );
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: disputeAction failed: $e');
      return false;
    }
  }

  // 4. Refund / Adjustment Control
  Future<List<Map<String, dynamic>>> fetchFinancialAdjustments() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminFinancialAdjustments);
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchFinancialAdjustments failed: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createFinancialAdjustment({
    required String bookingId,
    String? paymentId,
    String? workerId,
    required String type,
    required int amountPaise,
    required String reason,
  }) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.adminFinancialAdjustments,
        body: {
          'bookingId': bookingId,
          'paymentId': ?paymentId,
          'workerId': ?workerId,
          'type': type,
          'amountPaise': amountPaise,
          'reason': reason,
        },
      );
      if (res is Map<String, dynamic> && res['success'] == true && res['data'] is Map) {
        return Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (e) {
      debugPrint('AdminRepository: createFinancialAdjustment failed: $e');
    }
    return null;
  }

  // 5. Platform Health & Integration Monitor
  Future<Map<String, dynamic>?> fetchSystemHealthMonitor() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminSystemHealthMonitor);
      if (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>) {
        return res['data'] as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchSystemHealthMonitor failed: $e');
    }
    return null;
  }

  // Phase 3: Coupons Endpoints
  Future<List<Map<String, dynamic>>> fetchAdminCoupons() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminCoupons);
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminCoupons failed: ');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createAdminCoupon(Map<String, dynamic> body) async {
    try {
      final res = await ApiClient().post(ApiConfig.adminCoupons, body: body);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: createAdminCoupon failed: ');
      rethrow;
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateAdminCoupon(String id, Map<String, dynamic> body) async {
    try {
      final res = await ApiClient().patch(ApiConfig.adminCouponById(id), body: body);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: updateAdminCoupon failed: ');
      rethrow;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchCouponRedemptions(String id) async {
    try {
      final res = await ApiClient().get(ApiConfig.adminCouponRedemptions(id));
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCouponRedemptions failed: ');
    }
    return [];
  }

  // Phase 3: Cash Collection Endpoints
  Future<Map<String, dynamic>?> fetchCashCollectionSummary() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminCashCollectionSummary);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCashCollectionSummary failed: ');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchCashCollectionWorkers({String? search}) async {
    try {
      var url = ApiConfig.adminCashCollectionWorkers;
      if (search != null && search.isNotEmpty) {
        url += '?search=${Uri.encodeComponent(search)}';
      }
      final res = await ApiClient().get(url);
      if (res is List) {
        return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCashCollectionWorkers failed: ');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchCashCollectionWorkerDetail(String workerId) async {
    try {
      final res = await ApiClient().get(ApiConfig.adminCashCollectionWorkerDetail(workerId));
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchCashCollectionWorkerDetail failed: ');
    }
    return null;
  }

  Future<Map<String, dynamic>?> settleCashCollection(Map<String, dynamic> body) async {
    try {
      final res = await ApiClient().post(ApiConfig.adminCashCollectionSettle, body: body);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: settleCashCollection failed: ');
      rethrow;
    }
    return null;
  }

  Future<Map<String, dynamic>?> voidCashSettlement(String settlementId, String reason) async {
    try {
      final res = await ApiClient().post(
        ApiConfig.adminCashCollectionVoid(settlementId),
        body: {'reason': reason},
      );
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: voidCashSettlement failed: ');
      rethrow;
    }
    return null;
  }

  // Founder Control Layer (Phase 2.5)
  Future<Map<String, dynamic>?> fetchPlatformControls() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminControls);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchPlatformControls failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> updatePlatformControls(Map<String, dynamic> body) async {
    try {
      final res = await ApiClient().patch(ApiConfig.adminControls, body: body);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: updatePlatformControls failed: $e');
      rethrow;
    }
    return null;
  }

  // Founder Control Layer (Phase 2.5) Helpers
  Future<Map<String, dynamic>?> fetchAdminAlerts() async {
    try {
      final res = await ApiClient().get(ApiConfig.adminAlerts);
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchAdminAlerts failed: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchBookingEconomics(String bookingId) async {
    try {
      final res = await ApiClient().get(ApiConfig.adminBookingEconomics(bookingId));
      if (res is Map<String, dynamic>) {
        if (res['data'] is Map<String, dynamic>) return res['data'] as Map<String, dynamic>;
        return res;
      }
    } catch (e) {
      debugPrint('AdminRepository: fetchBookingEconomics failed: $e');
    }
    return null;
  }

  Future<bool> overrideBooking(String bookingId, Map<String, dynamic> body) async {
    try {
      final res = await ApiClient().post(ApiConfig.adminBookingOverride(bookingId), body: body);
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: overrideBooking failed: $e');
      return false;
    }
  }

  // ── B14: Wallet Ledger ──────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> fetchWalletLedger({
    int page = 1,
    int limit = 20,
    String? type,
    String? customerId,
  }) async {
    try {
      var url = '${ApiConfig.baseUrl}/api/v1/admin/wallet/ledger?page=$page&limit=$limit';
      if (type != null) url += '&type=$type';
      if (customerId != null) url += '&customerId=$customerId';
      final res = await ApiClient().get(url);
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchWalletLedger failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> adminWalletAdjust({
    required String customerId,
    required int amountPaise,
    required String type,
    required String reason,
    String? idempotencyKey,
  }) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/wallet/adjust', body: {
        'customerId': customerId,
        'amountPaise': amountPaise,
        'type': type,
        'reason': reason,
        if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
      });
      if (res is Map<String, dynamic> && res['success'] == true) return res['data'] as Map<String, dynamic>?;
      throw Exception(res is Map ? (res['error'] ?? 'Wallet adjust failed') : 'Wallet adjust failed');
    } catch (e) {
      debugPrint('AdminRepository: adminWalletAdjust failed: $e');
      rethrow;
    }
  }

  // ── B14: Dispatch Auto-Assign Rules ─────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchDispatchAutoAssignRules() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/dispatch/auto-assign-rules');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('AdminRepository: fetchDispatchAutoAssignRules failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> createDispatchAutoAssignRule({
    required String name,
    int radiusKm = 10,
    double minRating = 3.5,
    int maxConcurrentJobs = 2,
    bool skillMatchRequired = true,
    bool priorityCustomersFirst = false,
  }) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/dispatch/auto-assign-rules', body: {
        'name': name, 'radiusKm': radiusKm, 'minRating': minRating,
        'maxConcurrentJobs': maxConcurrentJobs, 'skillMatchRequired': skillMatchRequired,
        'priorityCustomersFirst': priorityCustomersFirst,
      });
      if (res is Map<String, dynamic> && res['success'] == true) return res['data'] as Map<String, dynamic>?;
      throw Exception(res is Map ? (res['error'] ?? 'Create rule failed') : 'Create rule failed');
    } catch (e) {
      debugPrint('AdminRepository: createDispatchAutoAssignRule failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> fetchDispatchManualOverrideLog({int page = 1, int limit = 20}) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/dispatch/manual-override-log?page=$page&limit=$limit');
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchDispatchManualOverrideLog failed: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> fetchNoShowCandidates() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/dispatch/no-show-candidates');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('AdminRepository: fetchNoShowCandidates failed: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> fetchDemandHeatmap({int days = 7}) async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/dispatch/demand-heatmap?days=$days');
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchDemandHeatmap failed: $e');
      rethrow;
    }
  }

  // ── B14: Tier Rules ─────────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchWorkerTierRules() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-tier-rules');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('AdminRepository: fetchWorkerTierRules failed: $e');
      rethrow;
    }
  }

  Future<bool> updateWorkerTierRule(String id, Map<String, dynamic> data) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/worker-tier-rules/$id', body: data);
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateWorkerTierRule failed: $e');
      rethrow;
    }
  }

  // ── B14: SLA Policies ───────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchSlaPoliciesB14() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/sla-policies');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('AdminRepository: fetchSlaPoliciesB14 failed: $e');
      rethrow;
    }
  }

  // ── B14: Changelog ──────────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchChangelog() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/changelog');
      if (res is Map<String, dynamic> && res['data'] is List) {
        return (res['data'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('AdminRepository: fetchChangelog failed: $e');
      rethrow;
    }
  }

  // ── B14: Onboarding Checklist ───────────────────────────────────────────────
  Future<Map<String, dynamic>?> fetchOnboardingChecklist() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/onboarding-checklist');
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchOnboardingChecklist failed: $e');
      rethrow;
    }
  }

  Future<bool> completeOnboardingStep(String step) async {
    try {
      final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/onboarding-checklist/$step/complete', body: {});
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: completeOnboardingStep failed: $e');
      rethrow;
    }
  }

  // ── B14: Notification Preferences ──────────────────────────────────────────
  Future<Map<String, dynamic>?> fetchNotificationPreferences() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/notification-preferences');
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchNotificationPreferences failed: $e');
      rethrow;
    }
  }

  Future<bool> updateNotificationPreferences(Map<String, dynamic> data) async {
    try {
      final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/notification-preferences', body: data);
      return res is Map<String, dynamic> && res['success'] == true;
    } catch (e) {
      debugPrint('AdminRepository: updateNotificationPreferences failed: $e');
      rethrow;
    }
  }

  // ── B15: Notification Bell ──────────────────────────────────────────────────
  Future<Map<String, dynamic>?> fetchNotificationBell() async {
    try {
      final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/notifications/bell');
      return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
    } catch (e) {
      debugPrint('AdminRepository: fetchNotificationBell failed: $e');
      rethrow;
    }
  }

  Future<bool> markBellAlertRead(String alertId) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/notifications/bell/$alertId/read', body: {});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<bool> markAllBellAlertsRead(List<String> alertIds) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/notifications/bell/read-all', body: {'alertIds': alertIds});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  // ── B15: Service Quality Ops ────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchQualityConfigs() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/quality-ops/configs');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> upsertQualityConfig(String serviceId, Map<String, dynamic> body) async {
    final res = await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/quality-ops/configs/$serviceId', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchProofReviewQueue({String? status}) async {
    var url = '${ApiConfig.baseUrl}/api/v1/admin/quality-ops/proof-queue';
    if (status != null) url += '?status=$status';
    final res = await ApiClient().get(url);
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> reviewProof(String bookingId, String decision, {String? reason}) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/quality-ops/proof-queue/$bookingId/review', body: {'decision': decision, if (reason != null) 'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  // ── B15: Cancellation Policy Engine ─────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchCancellationPolicies() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/cancellation-policies');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> createCancellationPolicy(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/cancellation-policies', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<Map<String, dynamic>?> simulateCancellationPolicy(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/cancellation-policies/simulate', body: body);
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  // ── B15: Service Area Ops ───────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchServiceAreaOps() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/service-areas-ops');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> updateServiceAreaOps(String id, Map<String, dynamic> body) async {
    final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/service-areas-ops/$id', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  // ── B15: Pricing Tools ──────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> bulkPricePreview(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/pricing-tools/bulk-preview', body: body);
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<bool> bulkPriceExecute(String rollbackToken, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/pricing-tools/bulk-execute', body: {'rollbackToken': rollbackToken, 'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  // ── B15: Inventory Ops, Vendors, Marketing, B2B, Live Ops Wall, Audit ──────
  Future<List<Map<String, dynamic>>> fetchInventoryOpsParts() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/inventory-ops/parts');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchWorkerKitIssues() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/inventory-ops/kit-issues');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> issueWorkerKit(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/inventory-ops/kit-issue', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchVendors() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/vendors');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> createVendor(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/vendors', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchVendorBills() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/vendors/bills');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> payVendorBill(String id, String reason) async {
    final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/vendors/bills/$id/pay', body: {'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchMarketingExpenses() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/marketing-expenses');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> createMarketingExpense(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/marketing-expenses', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchB2bAccountsV2() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/b2b-accounts');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> createB2bAccountV2(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/b2b-accounts', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<Map<String, dynamic>?> fetchLiveOpsWall() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/live-ops-wall');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> fetchAuditActionHeatmap() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/audit-safety/heatmap');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<List<Map<String, dynamic>>> fetchSuspiciousAlerts() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/audit-safety/suspicious-alerts');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> scanSuspiciousAlerts() async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/audit-safety/suspicious-alerts/scan', body: {});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<bool> createSlaPolicyB14(Map<String, dynamic> body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/sla-policies', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<Map<String, dynamic>?> fetchCsatList({int page = 1, int limit = 20}) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/csat?page=$page&limit=$limit');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> globalSearch(String query) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/global-search?q=${Uri.encodeQueryComponent(query)}');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  // ── B16: App Control Plane (Customer App, Customer Web, Worker App, Platform)
  Future<List<Map<String, dynamic>>> fetchAppControlSections(String appTarget, String sectionKey) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/sections/$appTarget/$sectionKey');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> createAppControlDraft(String appTarget, String sectionKey, Map<String, dynamic> configJson, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/sections/$appTarget/$sectionKey/draft', body: {'configJson': configJson, 'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<bool> publishAppControlVersion(String id, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/sections/$id/publish', body: {'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<bool> rollbackAppControlVersion(String id, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/sections/$id/rollback', body: {'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchFeatureFlagRules() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/flags');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> upsertFeatureFlagRule(String flagKey, Map<String, dynamic> body) async {
    final res = await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/app-control/flags/$flagKey', body: body);
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchLocalizationKeys({String? lang, String? search}) async {
    var url = '${ApiConfig.baseUrl}/api/v1/admin/app-control/localization';
    final qp = <String>[];
    if (lang != null) qp.add('lang=$lang');
    if (search != null && search.isNotEmpty) qp.add('search=${Uri.encodeQueryComponent(search)}');
    if (qp.isNotEmpty) url += '?${qp.join('&')}';
    final res = await ApiClient().get(url);
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<bool> upsertLocalizationKey(String key, String language, String value) async {
    final res = await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/app-control/localization', body: {'key': key, 'language': language, 'value': value});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchInAppMessages() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/messages');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchCmsPages() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/cms/pages');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchDamageClaims() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/damage-claims');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchWorkerDevices() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/devices');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> fetchEventFunnel() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/events/funnel');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<List<Map<String, dynamic>>> fetchLeakageFlags() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/leakage');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchCityLaunches() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/cities');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<List<Map<String, dynamic>>> fetchIncidentBanners() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/incident-banners');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> viewAsAppUser(String targetType, String id) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/view-as/$targetType/$id');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  // B16 extra convenience wrappers -----------------------------------------
  Future<Map<String, dynamic>?> createAppControlDraftJson(String appTarget, String sectionKey, String configJsonStr, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/sections/$appTarget/$sectionKey/draft', body: {'configJson': configJsonStr, 'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> fetchAppControlMissingTranslations() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/localization/missing');
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> updateCmsTestimonial(String id, bool verified, bool isVisible) async {
    final res = await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/app-control/cms/testimonials/$id', body: {'verified': verified, 'isVisible': isVisible});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> forceLogoutWorkerDevice(String id, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/devices/$id/force-logout', body: {'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> resolveLeakageFlag(String id, String resolutionAction, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/leakage/$id/resolve', body: {'resolutionAction': resolutionAction, 'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<bool> upsertFeatureFlagRuleParams(String flagKey, String appTarget, bool isEnabled, int rolloutPct, String reason) async {
    final res = await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/app-control/flags/$flagKey', body: {'appTarget': appTarget, 'isEnabled': isEnabled, 'rolloutPct': rolloutPct, 'reason': reason});
    return res is Map<String, dynamic> && res['success'] == true;
  }

  Future<List<Map<String, dynamic>>> fetchCmsTestimonials() async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/cms/testimonials');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> createCmsTestimonial(String customerName, String bookingId, String quote) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/cms/testimonials', body: {'customerName': customerName, 'bookingId': bookingId, 'quote': quote});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> upsertCmsPage(String slug, String title, String contentMarkdown) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/cms/pages', body: {'slug': slug, 'title': title, 'contentMarkdown': contentMarkdown});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> approveDamageClaim(String id, int workerLiabilityPaise, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/damage-claims/$id/approve', body: {'workerLiabilityPaise': workerLiabilityPaise, 'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<List<Map<String, dynamic>>> fetchWorkerConductStrikes(String workerId) async {
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-control/conduct/$workerId');
    return (res is Map<String, dynamic> && res['data'] is List) ? (res['data'] as List).cast<Map<String, dynamic>>() : [];
  }

  Future<Map<String, dynamic>?> addWorkerConductStrike(String workerId, String violationCode, String reason) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/conduct/strike', body: {'workerId': workerId, 'violationCode': violationCode, 'reason': reason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> createInAppMessage(String title, String body) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/messages', body: {'title': title, 'body': body});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> scanLeakageText(String text, {String? bookingId}) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/leakage/scan', body: {'text': text, if (bookingId != null) 'bookingId': bookingId});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> updateCityLaunch(String cityName, bool isLive, String goLiveReason) async {
    final res = await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/app-control/cities/$cityName', body: {'isLive': isLive, 'goLiveReason': goLiveReason});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  Future<Map<String, dynamic>?> createIncidentBanner(String title, String message, String severity) async {
    final res = await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-control/incident-banners', body: {'title': title, 'message': message, 'severity': severity});
    return res is Map<String, dynamic> ? (res['data'] as Map<String, dynamic>?) : null;
  }

  // ── B17 EXTENDED APP CONTROL ──────────────────────────────────────────────
  List<Map<String, dynamic>> _unwrapList(dynamic res) {
    if (res is Map && res['data'] is List) {
      return (res['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Map<String, dynamic> _unwrapMap(dynamic res) {
    if (res is Map && res['data'] is Map) {
      return Map<String, dynamic>.from(res['data'] as Map);
    }
    return {};
  }

  // 1. Payment Rules, Booking Rules, Feature Flag Rollouts
  Future<List<Map<String, dynamic>>> fetchB17PaymentRules() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/payment-rules'));

  Future<void> upsertB17PaymentRule(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/payment-rules', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17BookingRules() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/booking-rules'));

  Future<void> upsertB17BookingRule(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/booking-rules', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17FeatureFlagRollouts() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/feature-flag-rollouts'));

  Future<void> upsertB17FeatureFlagRollout(String flagKey, Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/feature-flag-rollouts/$flagKey', body: payload);

  // 2. Trust Display Rules
  Future<Map<String, dynamic>> fetchB17TrustDisplayRules() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/trust-display-rules'));

  Future<void> upsertB17TrustDisplayRules(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/trust-display-rules', body: payload);

  // 3. Job Offer Engine
  Future<Map<String, dynamic>> fetchB17JobOfferConfig() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/job-offer-config'));

  Future<void> upsertB17JobOfferConfig(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/job-offer-config', body: payload);

  // 4. Earnings & Withdrawals
  Future<Map<String, dynamic>> fetchB17PayoutScheduleConfig() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/payout-schedule-config'));

  Future<void> upsertB17PayoutScheduleConfig(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/payout-schedule-config', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17Withdrawals({String? status}) async {
    final q = status != null && status.isNotEmpty ? '?status=$status' : '';
    return _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/withdrawals$q'));
  }

  Future<void> reviewB17Withdrawal(String id, String action, String reason, {String? note, String? idempotencyKey}) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/withdrawals/$id/review', body: {
        'action': action,
        'reason': reason,
        if (note != null) 'note': note,
        if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
      });

  Future<List<Map<String, dynamic>>> fetchB17BankChangeRequests() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/bank-change-requests'));

  Future<void> reviewB17BankChangeRequest(String id, String action, String reason, {String? note}) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/bank-change-requests/$id/review', body: {
        'action': action,
        'reason': reason,
        if (note != null) 'note': note,
      });

  // 5. Worker Safety
  Future<Map<String, dynamic>> fetchB17WorkerSafetyConfig() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-safety-config'));

  Future<void> upsertB17WorkerSafetyConfig(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/worker-safety-config', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17MockLocationFlags() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/mock-location-flags'));

  Future<void> resolveB17MockLocationFlag(String id) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/mock-location-flags/$id/resolve', body: {});

  // 6. Worker Content
  Future<List<Map<String, dynamic>>> fetchB17WorkerAnnouncements() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-announcements'));

  Future<void> createB17WorkerAnnouncement(Map<String, dynamic> payload) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/worker-announcements', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17WorkerTrainingVideos() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-training-videos'));

  Future<void> createB17WorkerTrainingVideo(Map<String, dynamic> payload) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/worker-training-videos', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17WorkerSops() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-sops'));

  Future<void> createB17WorkerSop(Map<String, dynamic> payload) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/worker-sops', body: payload);

  Future<List<Map<String, dynamic>>> fetchB17WorkerFaqs() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/worker-faqs'));

  Future<void> createB17WorkerFaq(Map<String, dynamic> payload) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/worker-faqs', body: payload);

  // 7. Integration Health
  Future<List<Map<String, dynamic>>> fetchB17IntegrationHealth() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/integration-health'));

  Future<void> updateB17IntegrationHealth(String key, Map<String, dynamic> payload) async =>
      await ApiClient().patch('${ApiConfig.baseUrl}/api/v1/admin/integration-health/$key', body: payload);

  Future<Map<String, dynamic>> testSendB17Integration(String key) async =>
      _unwrapMap(await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/integration-health/$key/test-send', body: {}));

  // 8. Scheduler Jobs
  Future<List<Map<String, dynamic>>> fetchB17SchedulerJobs() async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/scheduler-jobs'));

  Future<void> createB17SchedulerJob(String name, String? cron) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/scheduler-jobs', body: {'name': name, if (cron != null) 'cronExpression': cron});

  Future<void> runNowB17SchedulerJob(String id) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/scheduler-jobs/$id/run-now', body: {});

  Future<void> retryB17SchedulerJob(String id) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/scheduler-jobs/$id/retry', body: {});

  // 9. Config Lifecycle
  Future<List<Map<String, dynamic>>> fetchB17ConfigLifecycle({String? configKey}) async {
    final q = configKey != null && configKey.isNotEmpty ? '?configKey=$configKey' : '';
    return _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle$q'));
  }

  Future<void> saveB17ConfigDraft(String configKey, Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle/$configKey/draft', body: payload);

  Future<void> approveB17ConfigLifecycle(String configKey) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle/$configKey/approve', body: {});

  Future<Map<String, dynamic>> publishB17ConfigLifecycle(String configKey, String reason) async =>
      _unwrapMap(await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle/$configKey/publish', body: {'reason': reason}));

  Future<void> rollbackB17ConfigLifecycle(String configKey, String rollbackToken, String reason) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle/$configKey/rollback', body: {'rollbackToken': rollbackToken, 'reason': reason});

  Future<List<Map<String, dynamic>>> fetchB17ConfigHistory(String configKey) async =>
      _unwrapList(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/config-lifecycle/$configKey/history'));

  // 10. Discovery Control & CMS Robots
  Future<Map<String, dynamic>> fetchB17DiscoveryControl() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/discovery-control'));

  Future<void> upsertB17DiscoveryControl(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/discovery-control', body: payload);

  Future<Map<String, dynamic>> fetchB17CmsRobots() async =>
      _unwrapMap(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/cms-robots'));

  Future<void> upsertB17CmsRobots(Map<String, dynamic> payload) async =>
      await ApiClient().put('${ApiConfig.baseUrl}/api/v1/admin/cms-robots', body: payload);

  // 11. App Coverage Map
  Future<Map<String, dynamic>> fetchB17AppCoverage({String? appId, String? status}) async {
    final params = <String>[];
    if (appId != null && appId != 'ALL') params.add('appId=$appId');
    if (status != null && status != 'ALL') params.add('status=$status');
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient().get('${ApiConfig.baseUrl}/api/v1/admin/app-coverage$q');
    return res is Map ? Map<String, dynamic>.from(res) : {};
  }

  Future<void> convertB17CoverageItem(String id, String configKey, String adminModule, String reason) async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-coverage/$id/convert', body: {
        'configKey': configKey,
        'adminModule': adminModule,
        'reason': reason,
      });

  Future<void> seedB17AppCoverage() async =>
      await ApiClient().post('${ApiConfig.baseUrl}/api/v1/admin/app-coverage/seed', body: {});
}