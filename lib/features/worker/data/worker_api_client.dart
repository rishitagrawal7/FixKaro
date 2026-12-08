import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/upload_content_type.dart';
import '../../../core/services/storage_service.dart';

class WorkerAuthUser {
  final String id;
  final String phone;
  final String role;

  const WorkerAuthUser({
    required this.id,
    required this.phone,
    required this.role,
  });

  factory WorkerAuthUser.fromJson(Map<String, dynamic> json) {
    return WorkerAuthUser(
      id: json['id'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      role: json['role'] as String? ?? 'CUSTOMER',
    );
  }
}

class WorkerApiClient {
  WorkerApiClient({
    http.Client? httpClient,
    FixKaroStorageService? storage,
    this.onSessionExpired,
  })  : _httpClient = httpClient ?? http.Client(),
        _storage = storage ?? FixKaroStorageService.instance;

  final VoidCallback? onSessionExpired;

  static const String keyAccessToken = 'worker_access_token';
  static const String keyRefreshToken = 'worker_refresh_token';
  static const String keyUserId = 'worker_user_id';
  static const String keyUserData = 'worker_user_data';

  final http.Client _httpClient;
  final FixKaroStorageService _storage;

  String? get accessToken => _storage.getString(keyAccessToken);
  String? get refreshToken => _storage.getString(keyRefreshToken);

  Map<String, String> _buildHeaders({Map<String, String>? customHeaders}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'x-request-id': 'req-wrk-${DateTime.now().microsecondsSinceEpoch}',
    };

    final token = accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }
    return headers;
  }

  Future<void> saveAuthSession({
    required WorkerAuthUser user,
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.setString(keyAccessToken, accessToken);
    await _storage.setString(keyRefreshToken, refreshToken);
    await _storage.setString(keyUserId, user.id);
    await _storage.setJson(keyUserData, {
      'id': user.id,
      'phone': user.phone,
      'role': user.role,
    });
  }

  Future<void> clearAuthSession() async {
    await _storage.remove(keyAccessToken);
    await _storage.remove(keyRefreshToken);
    await _storage.remove(keyUserId);
    await _storage.remove(keyUserData);
  }

  WorkerAuthUser? getStoredUser() {
    final json = _storage.getJson(keyUserData);
    if (json == null) return null;
    return WorkerAuthUser.fromJson(json);
  }

  Map<String, dynamic> _unwrapData(dynamic response) {
    if (response is Map<String, dynamic>) {
      final nested = response['data'];
      if (nested is Map<String, dynamic>) {
        return nested;
      }
      return response;
    }
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> requestOtp(String phone) async {
    final response = await _post(ApiConfig.workerRequestOtp, body: {'phone': phone});
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final response = await _post(
      ApiConfig.workerVerifyOtp,
      body: {'phone': phone, 'otp': otp},
    );
    return _unwrapData(response);
  }

  Future<void> logout() async {
    final token = refreshToken;
    try {
      if (token != null && token.isNotEmpty) {
        await _post(ApiConfig.logout, body: {'refreshToken': token});
      }
    } catch (e) {
      debugPrint('WorkerApiClient: logout API failed: $e');
    } finally {
      await clearAuthSession();
    }
  }

  Future<Map<String, dynamic>> completeOnboarding({
    required String fullName,
    String? email,
    String? avatarUrl,
    DateTime? dateOfBirth,
    String? gender,
    String? address,
    String? city,
    String? pincode,
    List<String> selectedServices = const [],
  }) async {
    final body = <String, dynamic>{
      'fullName': fullName,
      if (email != null && email.isNotEmpty) 'email': email,
      if (avatarUrl != null && avatarUrl.isNotEmpty) 'avatarUrl': avatarUrl,
      if (dateOfBirth != null) 'dateOfBirth': dateOfBirth.toIso8601String().split('T')[0],
      if (gender != null && gender.isNotEmpty) 'gender': gender,
      if (address != null && address.isNotEmpty) 'address': address,
      if (city != null && city.isNotEmpty) 'city': city,
      if (pincode != null && pincode.isNotEmpty) 'pincode': pincode,
      'selectedServices': selectedServices,
    };

    final response = await _post(ApiConfig.workerOnboarding, body: body);
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> updateProfile({
    String? fullName,
    String? email,
    String? avatarUrl,
    DateTime? dateOfBirth,
    String? gender,
    String? address,
    String? city,
    String? pincode,
    List<String>? selectedServices,
  }) async {
    final body = <String, dynamic>{
      'fullName': ?fullName,
      'email': ?email,
      'avatarUrl': ?avatarUrl,
      if (dateOfBirth != null) 'dateOfBirth': dateOfBirth.toIso8601String().split('T')[0],
      'gender': ?gender,
      'address': ?address,
      'city': ?city,
      'pincode': ?pincode,
      'selectedServices': ?selectedServices,
    };

    final response = await _patch(ApiConfig.workerProfile, body: body);
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> fetchProfile() async {
    final response = await _get(ApiConfig.workerProfile);
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> updateAvailability(bool isOnline) async {
    final response = await _patch(
      ApiConfig.workerAvailability,
      body: {'isOnline': isOnline},
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> fetchNotifications() async {
    final response = await _get(ApiConfig.workerNotifications);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> markNotificationRead(String id) async {
    final response = await _patch(ApiConfig.workerNotificationRead(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> markAllNotificationsRead() async {
    final response = await _patch(ApiConfig.workerNotificationsReadAll);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> registerFcmToken(String token) async {
    final response = await _post(
      ApiConfig.workerFcmToken,
      body: {'token': token},
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateLocation({
    required double latitude,
    required double longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? timestamp,
    String? bookingId,
  }) async {
    final Map<String, dynamic> body = {
      'latitude': latitude,
      'longitude': longitude,
    };
    if (accuracy != null) body['accuracy'] = accuracy;
    if (heading != null) body['heading'] = heading;
    if (speed != null) body['speed'] = speed;
    if (timestamp != null) body['timestamp'] = timestamp.toIso8601String();
    if (bookingId != null) body['bookingId'] = bookingId;

    final url = bookingId != null
        ? ApiConfig.workerJobLocation(bookingId)
        : ApiConfig.workerLocation;

    final response = await _post(url, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> arriveAtJob(
    String jobId, {
    double? latitude,
    double? longitude,
    bool? manualOverride,
    bool? isMockLocation,
    double? accuracyMeters,
  }) async {
    final body = <String, dynamic>{};
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (manualOverride != null) body['manualOverride'] = manualOverride;
    if (isMockLocation != null) body['isMockLocation'] = isMockLocation;
    if (accuracyMeters != null) body['accuracyMeters'] = accuracyMeters;
    final response = await _post(
      ApiConfig.workerJobArrive(jobId),
      body: body.isNotEmpty ? body : null,
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> initiateMaskedCall(String jobId) async {
    final response = await _post('${ApiConfig.baseUrl}/api/v1/worker/jobs/$jobId/call-initiate');
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> confirmCashCollection(String jobId, int amountPaise) async {
    final response = await _post(
      '${ApiConfig.baseUrl}/api/v1/worker/jobs/$jobId/collect-cash',
      body: {'amountPaise': amountPaise},
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createDevTestBooking({String? workerUserId}) async {
    final response = await _post(
      ApiConfig.devTestBooking,
      body: workerUserId != null ? {'workerUserId': workerUserId} : {},
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> submitKycDocument({
    required String documentType,
    required String documentNumber,
    String? documentUrl,
  }) async {
    final response = await _post(
      ApiConfig.workerKycSubmit,
      body: {
        'documentType': documentType,
        'documentNumber': documentNumber,
        'documentUrl': documentUrl,
      },
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchKycStatus() async {
    final response = await _get(ApiConfig.workerKycStatus);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchServiceAreas() async {
    final response = await _get(ApiConfig.workerServiceAreas);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addServiceArea({
    required String city,
    required String areaName,
    required String pincode,
  }) async {
    final response = await _post(
      ApiConfig.workerServiceAreas,
      body: {
        'city': city,
        'areaName': areaName,
        'pincode': pincode,
      },
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> removeServiceArea(String areaId) async {
    final response = await _delete(ApiConfig.workerServiceAreaById(areaId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchPayouts() async {
    final response = await _get(ApiConfig.workerPayouts);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> requestPayout({
    required int amountPaise,
    String? idempotencyKey,
  }) async {
    final body = <String, dynamic>{'amountPaise': amountPaise};
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      body['idempotencyKey'] = idempotencyKey;
    }
    final response = await _post(
      ApiConfig.workerPayoutRequest,
      body: body,
      extraHeaders: idempotencyKey != null && idempotencyKey.isNotEmpty
          ? {'Idempotency-Key': idempotencyKey}
          : null,
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchPaymentAccount() async {
    final response = await _get(ApiConfig.workerPaymentAccount);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchPaymentMethods() async {
    final response = await _get(ApiConfig.workerPaymentMethods);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addPaymentMethod({
    required String type,
    String? details,
    String? accountNumber,
    String? ifsc,
    String? accountHolderName,
    bool? isDefault,
  }) async {
    final body = <String, dynamic>{
      'type': type,
      'isDefault': isDefault,
    };
    if (details != null && details.isNotEmpty) body['details'] = details;
    if (accountNumber != null && accountNumber.isNotEmpty) body['accountNumber'] = accountNumber;
    if (ifsc != null && ifsc.isNotEmpty) body['ifsc'] = ifsc;
    if (accountHolderName != null && accountHolderName.isNotEmpty) body['accountHolderName'] = accountHolderName;

    final response = await _post(
      ApiConfig.workerPaymentMethods,
      body: body,
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updatePaymentMethod(
    String id, {
    bool? isDefault,
  }) async {
    final response = await _patch(
      ApiConfig.workerPaymentMethodById(id),
      body: {'isDefault': isDefault},
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deletePaymentMethod(String id) async {
    final response = await _delete(ApiConfig.workerPaymentMethodById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchPaymentPayouts() async {
    final response = await _get(ApiConfig.workerPaymentPayouts);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createPaymentPayout({
    required int amountPaise,
    String? payoutMethodId,
  }) async {
    final response = await _post(
      ApiConfig.workerPaymentPayouts,
      body: {
        'amountPaise': amountPaise,
        'payoutMethodId': payoutMethodId,
      },
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchPaymentPayoutById(String id) async {
    final response = await _get(ApiConfig.workerPaymentPayoutById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createJobExpense(
    String jobId, {
    required int amountPaise,
    required String description,
    String? category,
  }) async {
    final response = await _post(
      ApiConfig.workerJobExpenses(jobId),
      body: {
        'amountPaise': amountPaise,
        'description': description,
        'category': category,
      },
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchJobExpenses(String jobId) async {
    final response = await _get(ApiConfig.workerJobExpenses(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchExpenseById(String id) async {
    final response = await _get(ApiConfig.workerExpenseById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchJobChecklist(String jobId) async {
    final response = await _get(ApiConfig.workerJobChecklist(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateJobChecklistItem(
    String jobId,
    String itemId, {
    required bool completed,
  }) async {
    final response = await _patch(
      ApiConfig.workerJobChecklistItem(jobId, itemId),
      body: {'completed': completed},
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> attachJobProof(
    String jobId, {
    required String fileUrl,
    String? proofType,
  }) async {
    final response = await _post(
      ApiConfig.workerJobProof(jobId),
      body: {
        'fileUrl': fileUrl,
        'proofType': proofType,
      },
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchJobProof(String jobId) async {
    final response = await _get(ApiConfig.workerJobProof(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchEligibleJobs() async {
    final response = await _get(ApiConfig.workerEligibleJobs);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchActiveJob() async {
    final response = await _get(ApiConfig.workerActiveJob);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchJobHistory({String? status}) async {
    final uri = status != null
        ? '${ApiConfig.workerJobHistory}?status=$status'
        : ApiConfig.workerJobHistory;
    final response = await _get(uri);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchJobDetails(String jobId) async {
    final response = await _get(ApiConfig.workerJobById(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> acceptJob(String jobId) async {
    final response = await _post(ApiConfig.workerAcceptJob(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> declineJob(String jobId) async {
    final response = await _post(ApiConfig.workerDeclineJob(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> cancelJob(String jobId, {String? reason}) async {
    final response = await _post(
      ApiConfig.workerCancelJob(jobId),
      body: reason != null ? {'reason': reason} : null,
    );
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateJobStatus(
    String jobId,
    String status, {
    String? startJobOtp,
    String? completionPin,
  }) async {
    final body = <String, dynamic>{'status': status};
    if (startJobOtp != null && startJobOtp.isNotEmpty) {
      body['startJobOtp'] = startJobOtp;
    }
    if (completionPin != null && completionPin.isNotEmpty) {
      body['completionPin'] = completionPin;
    }
    final response = await _patch(
      ApiConfig.workerUpdateJobStatus(jobId),
      body: body,
    );
    return response as Map<String, dynamic>;
  }

  Future<dynamic> _get(String url) => _sendWithRetry(
        () => _httpClient.get(Uri.parse(url), headers: _buildHeaders()),
      );

  Future<dynamic> _post(String url, {Object? body, Map<String, String>? extraHeaders}) => _sendWithRetry(
        () => _httpClient.post(
          Uri.parse(url),
          headers: {..._buildHeaders(), ...?extraHeaders},
          body: body != null ? jsonEncode(body) : null,
        ),
      );

  Future<dynamic> _patch(String url, {Object? body}) => _sendWithRetry(
        () => _httpClient.patch(
          Uri.parse(url),
          headers: _buildHeaders(),
          body: body != null ? jsonEncode(body) : null,
        ),
      );

  Future<dynamic> _put(String url, {Object? body}) => _sendWithRetry(
        () => _httpClient.put(
          Uri.parse(url),
          headers: _buildHeaders(),
          body: body != null ? jsonEncode(body) : null,
        ),
      );

  Future<dynamic> _delete(String url) => _sendWithRetry(
        () => _httpClient.delete(
          Uri.parse(url),
          headers: _buildHeaders(),
        ),
      );

  /// Uploads a photo or document and returns its URL.
  Future<String> uploadFile(String kind, Uint8List bytes, {String? bookingId}) async {
    final contentType = uploadContentType(bytes);
    final response = await _sendWithRetry(
      () => _httpClient.post(
        ApiConfig.upload(kind, bookingId: bookingId),
        headers: _buildHeaders(customHeaders: {'Content-Type': contentType}),
        body: bytes,
      ),
      timeout: ApiConfig.uploadTimeout,
    );
    return (response as Map<String, dynamic>)['data']['url'] as String;
  }

  Future<dynamic> _sendWithRetry(
    Future<http.Response> Function() requestFn, {
    Duration timeout = ApiConfig.requestTimeout,
  }) async {
    try {
      final response = await requestFn().timeout(timeout);
      if (response.statusCode == 401) {
        final refreshed = await _attemptRefreshToken();
        if (refreshed) {
          final retryResponse = await requestFn().timeout(timeout);
          return _handleResponse(retryResponse);
        }
      }
      return _handleResponse(response);
    } on TimeoutException {
      throw const ApiException(
        code: 'NETWORK_TIMEOUT',
        message: 'The request timed out. Please check your internet connection and try again.',
        statusCode: 408,
      );
    } on SocketException {
      throw const ApiException(
        code: 'NO_INTERNET',
        message: 'Unable to connect to server. Please check your network connection.',
        statusCode: 0,
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        code: 'NETWORK_ERROR',
        message: 'Network communication failure: ${e.message}',
        statusCode: 0,
      );
    } on FormatException {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'Server returned an unparseable response format.',
        statusCode: 500,
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(
        code: 'UNKNOWN_ERROR',
        message: e.toString(),
        statusCode: 500,
      );
    }
  }

  Future<bool> _attemptRefreshToken() async {
    final token = refreshToken;
    if (token == null || token.isEmpty) {
      await clearAuthSession();
      onSessionExpired?.call();
      return false;
    }

    try {
      final response = await _httpClient
          .post(
            Uri.parse(ApiConfig.refreshToken),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': token}),
          )
          .timeout(ApiConfig.requestTimeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['data'] != null) {
          final data = decoded['data'] as Map<String, dynamic>;
          final newAccess = data['accessToken'] as String?;
          final newRefresh = data['refreshToken'] as String?;
          if (newAccess != null && newRefresh != null) {
            await _storage.setString(keyAccessToken, newAccess);
            await _storage.setString(keyRefreshToken, newRefresh);
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('WorkerApiClient: refresh failed: $e');
    }

    await clearAuthSession();
    onSessionExpired?.call();
    return false;
  }

  dynamic _handleResponse(http.Response response) {
    Map<String, dynamic> body = {};
    if (response.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        if (response.body.isNotEmpty) {
          try {
            body = jsonDecode(response.body) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    }

    final isSuccess =
        body['success'] == true || (response.statusCode >= 200 && response.statusCode < 300);

    if (isSuccess) {
      return body;
    }

    final errorObj = body['error'] as Map<String, dynamic>?;
    final code = errorObj?['code'] as String? ?? 'HTTP_${response.statusCode}';
    String message = errorObj?['message'] as String? ??
        'Request failed with status code ${response.statusCode}';

    if (response.statusCode >= 500) {
      if (message.contains('PrismaClient') ||
          message.contains('syntax error') ||
          message.contains('ECONNREFUSED') ||
          message.contains('Stack trace') ||
          message.toLowerCase().contains('fatal error')) {
        message = 'An unexpected server error occurred. Please try again shortly.';
      }
    }

    throw ApiException(
      code: code,
      message: message,
      statusCode: response.statusCode,
      requestId: errorObj?['requestId'] as String? ?? response.headers['x-request-id'],
    );
  }

  // Professional Profile
  Future<Map<String, dynamic>> fetchProfessionalProfile() async {
    final response = await _get(ApiConfig.workerProfessionalProfile);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateProfessionalProfile({
    String? headline,
    String? bio,
    int? yearsExperience,
    List<String>? languages,
    List<String>? skillTags,
    String? serviceDescription,
  }) async {
    final Map<String, dynamic> body = {};
    if (headline != null) body['headline'] = headline;
    if (bio != null) body['bio'] = bio;
    if (yearsExperience != null) body['yearsExperience'] = yearsExperience;
    if (languages != null) body['languages'] = languages;
    if (skillTags != null) body['skillTags'] = skillTags;
    if (serviceDescription != null) body['serviceDescription'] = serviceDescription;

    final response = await _patch(ApiConfig.workerProfessionalProfile, body: body);
    return response as Map<String, dynamic>;
  }

  // Ratings & Reviews
  Future<Map<String, dynamic>> fetchRatingsSummary() async {
    final response = await _get(ApiConfig.workerRatingsSummary);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchRatingsList() async {
    final response = await _get(ApiConfig.workerRatings);
    return response as Map<String, dynamic>;
  }

  // Support Tickets
  Future<Map<String, dynamic>> createSupportTicket({
    required String category,
    required String subject,
    required String description,
    String? bookingId,
    String? priority,
  }) async {
    final Map<String, dynamic> body = {
      'category': category,
      'subject': subject,
      'description': description,
    };
    if (bookingId != null) body['bookingId'] = bookingId;
    if (priority != null) body['priority'] = priority;

    final response = await _post(ApiConfig.workerSupportTickets, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchSupportTickets() async {
    final response = await _get(ApiConfig.workerSupportTickets);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchSupportTicketById(String id) async {
    final response = await _get(ApiConfig.workerSupportTicketById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addSupportTicketMessage(String ticketId, String messageText) async {
    final response = await _post(ApiConfig.workerSupportTicketMessages(ticketId), body: {
      'messageText': messageText,
    });
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchSupportTicketMessages(String ticketId) async {
    final response = await _get(ApiConfig.workerSupportTicketMessages(ticketId));
    return response as Map<String, dynamic>;
  }

  // Performance Dashboard
  Future<Map<String, dynamic>> fetchPerformanceDashboard({
    String? period,
    String? startDate,
    String? endDate,
  }) async {
    final queryParams = <String, String>{};
    if (period != null) queryParams['period'] = period;
    if (startDate != null) queryParams['startDate'] = startDate;
    if (endDate != null) queryParams['endDate'] = endDate;
    final uri = Uri.parse(ApiConfig.workerPerformanceDashboard)
        .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
    final response = await _get(uri.toString());
    return response as Map<String, dynamic>;
  }

  // Referral & Rewards
  Future<Map<String, dynamic>> fetchReferralCode() async {
    final response = await _get(ApiConfig.workerReferralCode);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> applyReferralCode(String code) async {
    final response = await _post(ApiConfig.workerReferralApply, body: {'referralCode': code});
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchReferrals() async {
    final response = await _get(ApiConfig.workerReferrals);
    return response as Map<String, dynamic>;
  }

  // Incentives & Bonuses
  Future<Map<String, dynamic>> fetchIncentives() async {
    final response = await _get(ApiConfig.workerIncentives);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchIncentiveById(String id) async {
    final response = await _get(ApiConfig.workerIncentiveById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchIncentiveHistory() async {
    final response = await _get(ApiConfig.workerIncentiveHistory);
    return response as Map<String, dynamic>;
  }

  // Account & Security Management
  Future<Map<String, dynamic>> fetchSessions() async {
    final response = await _get(ApiConfig.workerSessions);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> revokeSession(String sessionId) async {
    final response = await _post(ApiConfig.workerSessionRevoke, body: {'sessionId': sessionId});
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> revokeOtherSessions() async {
    final response = await _post(ApiConfig.workerSessionRevokeOthers);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> requestAccountDeletion({String? reason}) async {
    final Map<String, dynamic> body = {};
    if (reason != null) body['reason'] = reason;
    final response = await _post(ApiConfig.workerAccountDeletionRequest, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchAccountDeletionStatus() async {
    final response = await _get(ApiConfig.workerAccountDeletionRequest);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> cancelAccountDeletion() async {
    final response = await _post(ApiConfig.workerAccountDeletionCancel);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchSecurityLogs() async {
    final response = await _get(ApiConfig.workerSecurityLogs);
    return response as Map<String, dynamic>;
  }

  // Certificates & Licenses
  Future<Map<String, dynamic>> fetchCertificates() async {
    final response = await _get(ApiConfig.workerCertificates);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createCertificate(Map<String, dynamic> data) async {
    final response = await _post(ApiConfig.workerCertificates, body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchCertificateById(String id) async {
    final response = await _get(ApiConfig.workerCertificateById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateCertificate(String id, Map<String, dynamic> data) async {
    final response = await _patch(ApiConfig.workerCertificateById(id), body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deleteCertificate(String id) async {
    final response = await _delete(ApiConfig.workerCertificateById(id));
    return response as Map<String, dynamic>;
  }

  // Detailed Schedule & Calendar
  Future<Map<String, dynamic>> fetchSchedule() async {
    final response = await _get(ApiConfig.workerSchedule);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateWeeklySchedule(Map<String, dynamic> data) async {
    final response = await _put(ApiConfig.workerScheduleWeekly, body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addScheduleBreak(Map<String, dynamic> data) async {
    final response = await _post(ApiConfig.workerScheduleBreaks, body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deleteScheduleBreak(String id) async {
    final response = await _delete(ApiConfig.workerScheduleBreakById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addBlockedDate(Map<String, dynamic> data) async {
    final response = await _post(ApiConfig.workerScheduleBlockedDates, body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deleteBlockedDate(String id) async {
    final response = await _delete(ApiConfig.workerScheduleBlockedDateById(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addCustomAvailability(Map<String, dynamic> data) async {
    final response = await _post(ApiConfig.workerScheduleCustomAvailability, body: data);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchUpcomingSchedule() async {
    final response = await _get(ApiConfig.workerScheduleUpcoming);
    return response as Map<String, dynamic>;
  }

  // Job Communication
  Future<Map<String, dynamic>> fetchJobChatMessages(String jobId) async {
    final response = await _get(ApiConfig.workerJobMessages(jobId));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> sendJobChatMessage(String jobId, String messageText, {String? attachmentUrl}) async {
    final Map<String, dynamic> body = {'messageText': messageText};
    if (attachmentUrl != null) body['attachmentUrl'] = attachmentUrl;
    final response = await _post(ApiConfig.workerJobMessages(jobId), body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> markJobChatMessagesRead(String jobId) async {
    final response = await _patch(ApiConfig.workerJobMessagesRead(jobId));
    return response as Map<String, dynamic>;
  }

  // Live Location Telemetry
  Future<Map<String, dynamic>> updateWorkerLocation({
    required double latitude,
    required double longitude,
    String? bookingId,
  }) async {
    final Map<String, dynamic> body = {
      'latitude': latitude,
      'longitude': longitude,
    };
    if (bookingId != null) body['bookingId'] = bookingId;
    final response = await _post(ApiConfig.workerLocation, body: body);
    return response as Map<String, dynamic>;
  }

  // Emergency SOS Safety
  Future<Map<String, dynamic>> triggerSos({
    double? latitude,
    double? longitude,
    double? accuracy,
    String? bookingId,
    String? reason,
  }) async {
    final Map<String, dynamic> body = {};
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (accuracy != null) body['accuracy'] = accuracy;
    if (bookingId != null) body['bookingId'] = bookingId;
    if (reason != null) body['reason'] = reason;

    final response = await _post(ApiConfig.workerSos, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> resolveSos(String incidentId, {String? resolutionNotes}) async {
    final Map<String, dynamic> body = {};
    if (resolutionNotes != null) body['resolutionNotes'] = resolutionNotes;

    final response = await _post(ApiConfig.workerSosResolve(incidentId), body: body);
    return response as Map<String, dynamic>;
  }

  // 1. Shift & Attendance Tracker
  Future<Map<String, dynamic>> getShiftStatus() async {
    final response = await _get(ApiConfig.workerShiftsStatus);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> startShift() async {
    final response = await _post(ApiConfig.workerShiftsStart, body: {});
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> endShift() async {
    final response = await _post(ApiConfig.workerShiftsEnd, body: {});
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> toggleShiftBreak({required bool isStartingBreak}) async {
    final response = await _post(ApiConfig.workerShiftsBreak, body: {'isStartingBreak': isStartingBreak});
    return response as Map<String, dynamic>;
  }

  // 2. Personal Inventory Stock
  Future<List<dynamic>> getInventory() async {
    final response = await _get(ApiConfig.workerInventory);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  Future<Map<String, dynamic>> addInventoryItem({
    required String name,
    required String category,
    required int quantity,
    required String unit,
    int lowStockThreshold = 2,
    double? costRupees,
  }) async {
    final Map<String, dynamic> body = {
      'name': name,
      'category': category,
      'quantity': quantity,
      'unit': unit,
      'lowStockThreshold': lowStockThreshold,
      'costRupees': ?costRupees,
    };
    final response = await _post(ApiConfig.workerInventory, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateInventoryItem({
    required String id,
    int? quantity,
    String? name,
    int? lowStockThreshold,
    double? costRupees,
  }) async {
    final Map<String, dynamic> body = {};
    if (quantity != null) body['quantity'] = quantity;
    if (name != null) body['name'] = name;
    if (lowStockThreshold != null) body['lowStockThreshold'] = lowStockThreshold;
    if (costRupees != null) body['costRupees'] = costRupees;

    final response = await _patch(ApiConfig.workerInventoryById(id), body: body);
    return response as Map<String, dynamic>;
  }

  Future<void> deleteInventoryItem(String id) async {
    await _delete(ApiConfig.workerInventoryById(id));
  }

  // 3. Equipment & Tools
  Future<List<dynamic>> getTools() async {
    final response = await _get(ApiConfig.workerTools);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  Future<Map<String, dynamic>> registerTool({
    required String name,
    required String category,
    String condition = 'GOOD',
    String status = 'AVAILABLE',
    String? serialNumber,
    String? nextMaintenanceDate,
    String? notes,
  }) async {
    final Map<String, dynamic> body = {
      'name': name,
      'category': category,
      'condition': condition,
      'status': status,
      'serialNumber': ?serialNumber,
      'nextMaintenanceDate': ?nextMaintenanceDate,
      'notes': ?notes,
    };
    final response = await _post(ApiConfig.workerTools, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateTool({
    required String id,
    String? condition,
    String? status,
    String? nextMaintenanceDate,
    String? notes,
  }) async {
    final Map<String, dynamic> body = {};
    if (condition != null) body['condition'] = condition;
    if (status != null) body['status'] = status;
    if (nextMaintenanceDate != null) body['nextMaintenanceDate'] = nextMaintenanceDate;
    if (notes != null) body['notes'] = notes;

    final response = await _patch(ApiConfig.workerToolById(id), body: body);
    return response as Map<String, dynamic>;
  }

  // 4. Service SOP Guides
  Future<List<dynamic>> getServiceGuides({String? query, String? category}) async {
    final List<String> qParams = [];
    if (query != null && query.isNotEmpty) qParams.add('query=${Uri.encodeComponent(query)}');
    if (category != null && category.isNotEmpty) qParams.add('category=${Uri.encodeComponent(category)}');
    final qStr = qParams.isNotEmpty ? '?${qParams.join('&')}' : '';

    final response = await _get('${ApiConfig.workerGuides}$qStr');
    return (response['data'] as List<dynamic>?) ?? [];
  }

  // 5. Worker App Feedback
  Future<Map<String, dynamic>> submitFeedback({
    required String category,
    required String title,
    required String description,
    String? screenshotUrl,
  }) async {
    final Map<String, dynamic> body = {
      'category': category,
      'title': title,
      'description': description,
      'screenshotUrl': ?screenshotUrl,
    };
    final response = await _post(ApiConfig.workerFeedback, body: body);
    return response as Map<String, dynamic>;
  }

  Future<List<dynamic>> getFeedbackList() async {
    final response = await _get(ApiConfig.workerFeedback);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  // =========================================================================
  // 5 COMPLETELY NEW OPERATIONAL FEATURES
  // =========================================================================

  // 1. Service Warranty & Revisit Management
  Future<List<dynamic>> getWarranties() async {
    final response = await _get(ApiConfig.workerWarranties);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  Future<List<dynamic>> getWarrantyRevisits() async {
    final response = await _get(ApiConfig.workerWarrantyRevisits);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  Future<Map<String, dynamic>> createWarrantyRevisit({
    required String originalBookingId,
    required String customerIssue,
    String? customerName,
    String? customerAddress,
  }) async {
    final body = {
      'originalBookingId': originalBookingId,
      'customerIssue': customerIssue,
      'customerName': ?customerName,
      'customerAddress': ?customerAddress,
    };
    final response = await _post(ApiConfig.workerWarrantyRevisits, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateWarrantyRevisitStatus(
    String id, {
    required String status,
    String? invalidReason,
  }) async {
    final body = {
      'status': status,
      'invalidReason': ?invalidReason,
    };
    final response = await _patch(ApiConfig.workerWarrantyRevisitStatus(id), body: body);
    return response as Map<String, dynamic>;
  }

  // 2. AMC Recurring Services
  Future<List<dynamic>> getAmcSubscriptions() async {
    final response = await _get(ApiConfig.workerAmcSubscriptions);
    return (response['data'] as List<dynamic>?) ?? [];
  }

  Future<Map<String, dynamic>> updateAmcStatus(String id, {required String status}) async {
    final response = await _patch(ApiConfig.workerAmcStatus(id), body: {'status': status});
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> completeAmcCycle(String id) async {
    final response = await _post(ApiConfig.workerAmcComplete(id));
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> requestAmcChange(
    String id, {
    required String requestedDate,
    String? reason,
  }) async {
    final body = {
      'requestedDate': requestedDate,
      'reason': ?reason,
    };
    final response = await _post(ApiConfig.workerAmcRequestChange(id), body: body);
    return response as Map<String, dynamic>;
  }

  // 3. Worker Professional Portfolio
  Future<Map<String, dynamic>> getPortfolio() async {
    final response = await _get(ApiConfig.workerPortfolio);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> updatePortfolioProfile({
    String? aboutMe,
    int? experienceYears,
    List<String>? specializations,
    List<String>? languages,
    List<dynamic>? workExperience,
  }) async {
    final body = <String, dynamic>{
      'aboutMe': ?aboutMe,
      'experienceYears': ?experienceYears,
      'specializations': ?specializations,
      'languages': ?languages,
      'workExperience': ?workExperience,
    };
    final response = await _patch(ApiConfig.workerPortfolioProfile, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> addPortfolioItem({
    required String title,
    required String service,
    required String description,
    List<String>? photoUrls,
    String? completedDate,
    String? achievement,
  }) async {
    final body = {
      'title': title,
      'service': service,
      'description': description,
      'photoUrls': ?photoUrls,
      'completedDate': ?completedDate,
      'achievement': ?achievement,
    };
    final response = await _post(ApiConfig.workerPortfolioItems, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updatePortfolioItem(
    String id, {
    String? title,
    String? service,
    String? description,
    List<String>? photoUrls,
    String? completedDate,
    String? achievement,
  }) async {
    final body = <String, dynamic>{
      'title': ?title,
      'service': ?service,
      'description': ?description,
      'photoUrls': ?photoUrls,
      'completedDate': ?completedDate,
      'achievement': ?achievement,
    };
    final response = await _patch(ApiConfig.workerPortfolioItemById(id), body: body);
    return response as Map<String, dynamic>;
  }

  Future<void> deletePortfolioItem(String id) async {
    await _delete(ApiConfig.workerPortfolioItemById(id));
  }

  Future<List<dynamic>> reorderPortfolioItems(List<String> itemIds) async {
    final response = await _put(ApiConfig.workerPortfolioReorder, body: {'itemIds': itemIds});
    return (response['data'] as List<dynamic>?) ?? [];
  }

  // 4. Digital Worker ID & Verification Card
  Future<Map<String, dynamic>> getIdCard() async {
    final response = await _get(ApiConfig.workerIdCard);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> verifyWorkerPublic(String workerId) async {
    final response = await _get(ApiConfig.verifyWorkerPublic(workerId));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 5. Privacy & Data Control Center
  Future<Map<String, dynamic>> getPrivacySettings() async {
    final response = await _get(ApiConfig.workerPrivacySettings);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> updatePrivacySettings({
    String? profileVisibility,
    String? customerContactVisibility,
    String? locationSharingStatus,
    bool? marketingOptIn,
  }) async {
    final body = <String, dynamic>{
      'profileVisibility': ?profileVisibility,
      'customerContactVisibility': ?customerContactVisibility,
      'locationSharingStatus': ?locationSharingStatus,
      'marketingOptIn': ?marketingOptIn,
    };
    final response = await _patch(ApiConfig.workerPrivacySettings, body: body);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getStoredDataSummary() async {
    final response = await _get(ApiConfig.workerStoredDataSummary);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> requestDataArchive() async {
    final response = await _post(ApiConfig.workerDownloadData);
    return response as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deactivateAccount({
    required String confirmationText,
    String? reason,
  }) async {
    final body = {
      'confirmationText': confirmationText,
      'reason': ?reason,
    };
    final response = await _post(ApiConfig.workerDeactivateAccount, body: body);
    return response as Map<String, dynamic>;
  }

  // 33. Smart Job Earnings Preview
  Future<Map<String, dynamic>> getSmartEarningsPreview(String bookingId) async {
    final response = await _get(ApiConfig.workerSmartEarnings(bookingId));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 34. Smart Route Planner
  Future<Map<String, dynamic>> getSmartRoutePlan() async {
    final response = await _get(ApiConfig.workerRoutePlan);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 35. Customer Preferences & Service Notes
  Future<Map<String, dynamic>> getCustomerPreferencesAndNotes(String bookingId) async {
    final response = await _get(ApiConfig.workerCustomerPreferences(bookingId));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> addCustomerServiceNote(String bookingId, String note) async {
    final response = await _post(ApiConfig.workerServiceNotes(bookingId), body: {'note': note});
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 36. Smart Job Conflict & Double-Booking Guard
  Future<Map<String, dynamic>> checkJobConflict({
    required String targetBookingId,
    String? scheduledTime,
    int? durationMinutes,
    String? locality,
  }) async {
    final body = {
      'targetBookingId': targetBookingId,
      'scheduledTime': ?scheduledTime,
      'durationMinutes': ?durationMinutes,
      'locality': ?locality,
    };
    final response = await _post(ApiConfig.workerJobConflictCheck, body: body);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 37. Worker Reliability & Trust Score
  Future<Map<String, dynamic>> getWorkerReliabilityScore() async {
    final response = await _get(ApiConfig.workerReliabilityScore);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 38. Worker Tax / GST Document Center
  Future<Map<String, dynamic>> fetchTaxDocuments() async {
    final response = await _get(ApiConfig.workerTaxDocuments);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> fetchTaxDocumentByYear(String year) async {
    final response = await _get(ApiConfig.workerTaxDocumentByYear(year));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 39. Digital Job Receipt / Service Document
  Future<Map<String, dynamic>> fetchJobReceipt(String jobId) async {
    final response = await _get(ApiConfig.workerJobReceipt(jobId));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 40. App Update & Maintenance Center
  Future<Map<String, dynamic>> fetchAppStatus() async {
    final response = await _get(ApiConfig.workerAppStatus);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 41. Customer Tips
  Future<Map<String, dynamic>> submitTip(String bookingId, int amountPaise, {String? idempotencyKey}) async {
    final response = await _post(ApiConfig.customerSubmitTip(bookingId), body: {
      'amountPaise': amountPaise,
      'idempotencyKey': ?idempotencyKey,
    });
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> fetchWorkerTips() async {
    final response = await _get(ApiConfig.workerTips);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 42. Performance Bonus Engine
  Future<Map<String, dynamic>> fetchPerformanceBonus() async {
    final response = await _get(ApiConfig.workerPerformanceBonus);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> claimPerformanceBonus() async {
    final response = await _post(ApiConfig.workerClaimBonus, body: {});
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 43. Emergency Job Replacement
  Future<Map<String, dynamic>> requestEmergencyReplacement(String bookingId, {required String reason, String? notes}) async {
    final response = await _post(ApiConfig.workerRequestReplacement(bookingId), body: {
      'reason': reason,
      'notes': ?notes,
    });
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> fetchEmergencyReplacementStatus(String bookingId) async {
    final response = await _get(ApiConfig.workerReplacementStatus(bookingId));
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 44. Job Quality Report
  Future<Map<String, dynamic>> submitJobQualityReport(String bookingId, {
    required String category,
    required String description,
    String? photoUrl,
  }) async {
    final response = await _post(ApiConfig.workerSubmitQualityReport(bookingId), body: {
      'category': category,
      'description': description,
      'photoUrl': ?photoUrl,
    });
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<List<dynamic>> fetchJobQualityReports(String bookingId) async {
    final response = await _get(ApiConfig.workerGetQualityReports(bookingId));
    return (response['data'] as List<dynamic>?) ?? [];
  }

  // 45. Worker Earnings Advance
  Future<Map<String, dynamic>> fetchEarningsAdvanceEligibility() async {
    final response = await _get(ApiConfig.workerEarningsAdvanceEligibility);
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> requestEarningsAdvance(int amountPaise) async {
    final response = await _post(ApiConfig.workerRequestEarningsAdvance, body: {
      'amountPaise': amountPaise,
    });
    return (response['data'] as Map<String, dynamic>?) ?? {};
  }

  // 46. Demand Heatmap
  Future<Map<String, dynamic>> fetchDemandHeatmap({String? city}) async {
    final response = await _get(ApiConfig.workerDemandHeatmap(city: city));
    return response;
  }

  // 47. Peak Pay / Surge
  Future<Map<String, dynamic>> fetchPeakPayZones() async {
    final response = await _get(ApiConfig.workerPeakPayZones);
    return response;
  }

  Future<Map<String, dynamic>> fetchJobPeakPay(String jobId) async {
    final response = await _get(ApiConfig.workerJobPeakPay(jobId));
    return response;
  }

  // 48. Worker Referrals (Enhanced)
  Future<Map<String, dynamic>> fetchEnhancedReferrals() async {
    final response = await _get(ApiConfig.workerEnhancedReferrals);
    return response;
  }

  Future<Map<String, dynamic>> claimReferralReward() async {
    final response = await _post(ApiConfig.workerClaimReferralReward);
    return response;
  }

  // 49. Insurance & Claims Center
  Future<Map<String, dynamic>> fetchInsurancePolicy() async {
    final response = await _get(ApiConfig.workerInsurancePolicy);
    return response;
  }

  Future<Map<String, dynamic>> fetchInsuranceClaims() async {
    final response = await _get(ApiConfig.workerInsuranceClaims);
    return response;
  }

  Future<Map<String, dynamic>> createInsuranceClaim({
    required String claimType,
    required String incidentDate,
    required String description,
    required String hospitalOrVendorName,
    required double requestedAmountRupees,
    List<String>? proofDocuments,
  }) async {
    final response = await _post(ApiConfig.workerInsuranceClaims, body: {
      'claimType': claimType,
      'incidentDate': incidentDate,
      'description': description,
      'hospitalOrVendorName': hospitalOrVendorName,
      'requestedAmountRupees': requestedAmountRupees,
      'proofDocuments': ?proofDocuments,
    });
    return response;
  }

  // 50. Benefits Hub
  Future<Map<String, dynamic>> fetchBenefitsHub() async {
    final response = await _get(ApiConfig.workerBenefitsHub);
    return response;
  }

  // 51. Training Academy
  Future<Map<String, dynamic>> fetchAcademyCourses() async {
    final response = await _get(ApiConfig.workerAcademyCourses);
    return response;
  }

  Future<Map<String, dynamic>> fetchAcademyCourseDetails(String courseId) async {
    final response = await _get(ApiConfig.workerAcademyCourseDetails(courseId));
    return response;
  }

  Future<Map<String, dynamic>> submitAcademyQuiz(String courseId, List<int> answers) async {
    final response = await _post(ApiConfig.workerAcademySubmitQuiz(courseId), body: {
      'answers': answers,
    });
    return response;
  }

  // 52. Career Ranks
  Future<Map<String, dynamic>> fetchCareerRanks() async {
    final response = await _get(ApiConfig.workerCareerRanks);
    return response;
  }

  // 53. Worker Community
  Future<Map<String, dynamic>> fetchCommunityFeed() async {
    final response = await _get(ApiConfig.workerCommunityFeed);
    return response;
  }

  Future<Map<String, dynamic>> reactCommunityPost(String postId, String reaction) async {
    final response = await _post(ApiConfig.workerCommunityReact(postId), body: {
      'reaction': reaction,
    });
    return response;
  }

  Future<Map<String, dynamic>> markCommunityPostRead(String postId) async {
    final response = await _post(ApiConfig.workerCommunityRead(postId));
    return response;
  }

  // 54. Job Preference
  Future<Map<String, dynamic>> setJobPreference(String jobId, bool isPreferred, {String? preferenceNote}) async {
    final response = await _post(ApiConfig.workerJobPreference(jobId), body: {
      'isPreferred': isPreferred,
      'preferenceNote': ?preferenceNote,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchJobPreferences() async {
    final response = await _get(ApiConfig.workerJobPreferences);
    return response;
  }

  // 55. Job Chat + Safe Photos
  Future<Map<String, dynamic>> sendJobChatPhoto(String jobId, String photoUrl, {String? caption}) async {
    final response = await _post(ApiConfig.workerJobMessagePhoto(jobId), body: {
      'photoUrl': photoUrl,
      'caption': ?caption,
    });
    return response;
  }

  // 56. Extra Work Quotation
  Future<Map<String, dynamic>> createExtraWorkQuote(String jobId, {
    required String title,
    required String description,
    required int partsCostPaise,
    required int laborCostPaise,
  }) async {
    final response = await _post(ApiConfig.workerExtraWorkQuotes(jobId), body: {
      'title': title,
      'description': description,
      'partsCostPaise': partsCostPaise,
      'laborCostPaise': laborCostPaise,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchExtraWorkQuotes(String jobId) async {
    final response = await _get(ApiConfig.workerExtraWorkQuotes(jobId));
    return response;
  }

  Future<Map<String, dynamic>> updateExtraWorkQuoteStatus(String jobId, String quoteId, String status) async {
    final response = await _patch(ApiConfig.workerExtraWorkQuoteStatus(jobId, quoteId), body: {
      'status': status,
    });
    return response;
  }

  // 57. Material Request
  Future<Map<String, dynamic>> createMaterialRequest(String jobId, {
    required String itemName,
    required int quantity,
    String? unit,
    required int estimatedCostPaise,
    String? justification,
    String? catalogItemId,
  }) async {
    final response = await _post(ApiConfig.workerMaterialRequests(jobId), body: {
      'itemName': itemName,
      'quantity': quantity,
      'unit': ?unit,
      'estimatedCostPaise': estimatedCostPaise,
      'justification': ?justification,
      'catalogItemId': ?catalogItemId,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchMaterialRequests(String jobId) async {
    final response = await _get(ApiConfig.workerMaterialRequests(jobId));
    return response;
  }

  Future<Map<String, dynamic>> updateMaterialRequestStatus(String jobId, String requestId, String status, {
    String? receiptUrl,
    int? actualCostPaise,
  }) async {
    final response = await _patch(ApiConfig.workerMaterialRequestStatus(jobId, requestId), body: {
      'status': status,
      'receiptUrl': ?receiptUrl,
      'actualCostPaise': ?actualCostPaise,
    });
    return response;
  }

  // 58. Before / After Proof
  Future<Map<String, dynamic>> submitBeforeAfterProof(String jobId, {
    required List<String> beforePhotos,
    required List<String> afterPhotos,
    required List<Map<String, dynamic>> checklistCompleted,
    required String workSummary,
  }) async {
    final response = await _post(ApiConfig.workerBeforeAfterProof(jobId), body: {
      'beforePhotos': beforePhotos,
      'afterPhotos': afterPhotos,
      'checklistCompleted': checklistCompleted,
      'workSummary': workSummary,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchBeforeAfterProof(String jobId) async {
    final response = await _get(ApiConfig.workerBeforeAfterProof(jobId));
    return response;
  }

  // 59. Job Time Tracker
  Future<Map<String, dynamic>> recordJobTimeTrackerAction(String jobId, String action, {String? note}) async {
    final response = await _post(ApiConfig.workerJobTimeTrackerAction(jobId), body: {
      'action': action,
      'note': ?note,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchJobTimeTracker(String jobId) async {
    final response = await _get(ApiConfig.workerJobTimeTracker(jobId));
    return response;
  }

  // 60. Customer No-Show
  Future<Map<String, dynamic>> recordNoShowContactAttempt(String jobId, String channel, {String? note}) async {
    final response = await _post(ApiConfig.workerNoShowAttempt(jobId), body: {
      'channel': channel,
      'note': ?note,
    });
    return response;
  }

  Future<Map<String, dynamic>> fetchNoShowStatus(String jobId) async {
    final response = await _get(ApiConfig.workerNoShowStatus(jobId));
    return response;
  }

  Future<Map<String, dynamic>> resolveCustomerNoShow(String jobId) async {
    final response = await _post(ApiConfig.workerNoShowResolve(jobId));
    return response;
  }

  // 61. Earning Goals
  Future<Map<String, dynamic>> fetchWorkerEarningGoals() async {
    final response = await _get(ApiConfig.workerEarningGoals);
    return response;
  }

  Future<Map<String, dynamic>> setWorkerEarningGoals({int? dailyTargetPaise, int? weeklyTargetPaise}) async {
    final response = await _put(ApiConfig.workerEarningGoals, body: {
      'dailyTargetPaise': ?dailyTargetPaise,
      'weeklyTargetPaise': ?weeklyTargetPaise,
    });
    return response;
  }
}
