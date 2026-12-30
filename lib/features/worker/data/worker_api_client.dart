import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/change_guard.dart';
import '../../../core/network/retry_read.dart';
import '../../../core/network/step_up_coordinator.dart';
import '../../../core/network/upload_content_type.dart';
import '../../../core/services/localization_service.dart';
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

    headers.addAll(DeviceIdentity.headers(_storage));
    final proof = StepUpCoordinator.activeProof;
    if (proof != null) headers[StepUpCoordinator.proofHeader] = proof;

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

  /// Truecaller 1-tap: a single-use state from the server, then the code Truecaller gave the app.
  Future<String> truecallerState() async {
    final response = await _post(ApiConfig.workerTruecallerState, body: <String, dynamic>{});
    return _unwrapData(response)['state'] as String;
  }

  Future<Map<String, dynamic>> truecallerVerify({
    required String authorizationCode,
    required String state,
    required String codeVerifier,
  }) async {
    final response = await _post(
      ApiConfig.workerTruecallerVerify,
      body: {'authorizationCode': authorizationCode, 'state': state, 'codeVerifier': codeVerifier},
    );
    return _unwrapData(response);
  }

  /// A POST to one of the step-up endpoints; returns the response data.
  Future<Map<String, dynamic>> stepUpPost(String url, Map<String, dynamic> body) async =>
      _unwrapData(await _post(url, body: body));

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
    return _requireJobActionAcknowledgement(response);
  }

  Future<Map<String, dynamic>> confirmCashCollection(String jobId, int amountPaise, {String? idempotencyKey}) async {
    final response = await _post(
      '${ApiConfig.baseUrl}/api/v1/worker/jobs/$jobId/collect-cash',
      body: {'amountPaise': amountPaise},
      extraHeaders: idempotencyKey == null ? null : {'X-Idempotency-Key': idempotencyKey},
    );
    return _requireJobActionAcknowledgement(response);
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

  Future<Map<String, dynamic>> fetchPayoutEligibility() async {
    final response = await _get(ApiConfig.workerPayoutEligibility);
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

  Future<Map<String, dynamic>> updateJobProgress(String jobId, String progress) async {
    final response = await _patch(ApiConfig.updateJobProgress(jobId), body: {'progress': progress});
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

  Future<Map<String, dynamic>> fetchAssignedJobs() async {
    final response = await _get(ApiConfig.workerAssignedJobs);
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
    return _requireJobActionAcknowledgement(response);
  }

  Map<String, dynamic> _requireJobActionAcknowledgement(dynamic response) {
    if (response is Map<String, dynamic> && response['success'] == true) {
      return response;
    }
    // A gateway response or an incomplete envelope cannot confirm a job change.
    throw ApiException(
      code: 'INVALID_RESPONSE',
      message: tr('err_result_unknown'),
      statusCode: 502,
      outcomeUnknown: true,
    );
  }

  Future<dynamic> _get(String url) => _sendWithRetry(
        () => _httpClient.get(Uri.parse(url), headers: _buildHeaders()),
        isRead: true,
      );

  Future<dynamic> _post(String url, {Object? body, Map<String, String>? extraHeaders}) => _change(
      'POST', url, body, extraHeaders,
      (uri, headers, encoded) => _httpClient.post(uri, headers: headers, body: encoded), mayHaveChanged(url));

  Future<dynamic> _patch(String url, {Object? body}) => _change(
      'PATCH', url, body, null, (uri, headers, encoded) => _httpClient.patch(uri, headers: headers, body: encoded), true);

  Future<dynamic> _put(String url, {Object? body}) => _change(
      'PUT', url, body, null, (uri, headers, encoded) => _httpClient.put(uri, headers: headers, body: encoded), true);

  Future<dynamic> _delete(String url) => _change(
      'DELETE', url, null, null, (uri, headers, encoded) => _httpClient.delete(uri, headers: headers), true);

  /// Every change goes through [ChangeGuard]: one request per double tap, one key per unanswered one.
  Future<dynamic> _change(String method, String url, Object? body, Map<String, String>? extraHeaders,
      Future<http.Response> Function(Uri, Map<String, String>, String?) send, bool changes) {
    final encoded = body != null ? jsonEncode(body) : null;
    Future<dynamic> go(String? key) => _sendWithRetry(
          () => send(Uri.parse(url),
              {..._buildHeaders(), if (key != null) ChangeGuard.header: key, ...?extraHeaders}, encoded),
          changes: changes,
        );
    if (!mayHaveChanged(url)) return go(null);
    final named = extraHeaders?.keys.any((k) => k.toLowerCase().contains('idempotency-key')) ?? false;
    final who = FixKaroStorageService.accountOf(_storage.getString(keyAccessToken));
    return ChangeGuard.run('$who|$method|$url', '$encoded|${extraHeaders ?? ''}', (key) => go(named ? null : key));
  }

  /// Uploads a photo or document and returns its URL.
  Future<String> uploadFile(String kind, Uint8List bytes, {String? bookingId}) async {
    checkUploadSize(kind, bytes.length);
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
    bool isRead = false,
    bool changes = false,
  }) async {
    try {
      final response = isRead ? await sendRead(requestFn, timeout) : await requestFn().timeout(timeout);
      if (response.statusCode == 401) {
        final refreshed = await _attemptRefreshToken();
        if (refreshed) {
          final retryResponse = await requestFn().timeout(timeout);
          // Still refused with a new token: blocked or deleted, so the session is over
          if (retryResponse.statusCode == 401 && _errorCode(retryResponse.body) != 'INVALID_CREDENTIALS') {
            ApiClient.sessionEndCode = _errorCode(retryResponse.body);
            await clearAuthSession();
            onSessionExpired?.call();
          }
          return await _finish(requestFn, retryResponse, timeout);
        }
      }
      return await _finish(requestFn, response, timeout);
    } on TimeoutException {
      throw ApiException(
        code: 'NETWORK_TIMEOUT',
        message: tr(changes ? 'err_result_unknown' : 'err_offline'),
        statusCode: 408,
        outcomeUnknown: changes,
      );
    } on SocketException catch (e) {
      final unknown = changes && !neverSent(e);
      throw ApiException(
        code: unknown ? 'NETWORK_ERROR' : 'NO_INTERNET',
        message: tr(unknown ? 'err_result_unknown' : 'err_offline'),
        statusCode: 0,
        outcomeUnknown: unknown,
      );
    } on http.ClientException {
      throw ApiException(
        code: 'NETWORK_ERROR',
        message: tr(changes ? 'err_result_unknown' : 'err_offline'),
        statusCode: 0,
        outcomeUnknown: changes,
      );
    } on ApiException catch (e) {
      if (!changes || !gatewayLeftUnknown(e.statusCode, e.code)) rethrow;
      throw ApiException(
        code: e.code,
        message: tr('err_result_unknown'),
        statusCode: e.statusCode,
        requestId: e.requestId,
        outcomeUnknown: true,
      );
    } on FormatException {
      throw ApiException(
        code: 'INVALID_RESPONSE',
        message: tr('err_server'),
        statusCode: 500,
      );
    } catch (e) {
      throw ApiException(
        code: 'UNKNOWN_ERROR',
        message: e.toString(),
        statusCode: 500,
      );
    }
  }

  /// Reads the answer; when the server wants a fresh confirmation, asks the person and sends the request once more with the proof.
  Future<dynamic> _finish(Future<http.Response> Function() requestFn, http.Response response, Duration timeout) async {
    try {
      return _handleResponse(response);
    } on ApiException catch (e) {
      if (e.statusCode != 403 || !StepUpCoordinator.isStepUpError(e.code)) rethrow;
      final proof = await StepUpCoordinator.obtain(e.purpose, worker: true);
      if (proof == null) rethrow;
      return _handleResponse(await StepUpCoordinator.withProof(proof, () => requestFn().timeout(timeout)));
    }
  }

  static Future<bool>? _refreshing;

  /// Every request that finds the token expired shares one refresh: the server treats a second
  /// use of the same refresh token as theft and ends the session everywhere.
  Future<bool> _attemptRefreshToken() => _refreshing ??= _refreshToken().whenComplete(() => _refreshing = null);

  Future<bool> _refreshToken() async {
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
            headers: {'Content-Type': 'application/json', ...DeviceIdentity.headers(_storage)},
            body: jsonEncode({'refreshToken': token}),
          )
          .timeout(ApiConfig.requestTimeout);

      // Only the server saying no ends the session; a server error or timeout keeps the worker signed in
      if (response.statusCode != 200 && response.statusCode != 401 && response.statusCode != 403) {
        return false;
      }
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
      // No connection: try again on the next request
      debugPrint('WorkerApiClient: refresh failed: $e');
      return false;
    }

    await clearAuthSession();
    onSessionExpired?.call();
    return false;
  }

  static String? _errorCode(String body) {
    try {
      return ((jsonDecode(body) as Map)['error'] as Map)['code'] as String?;
    } catch (_) {
      return null;
    }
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
        message = tr('err_server');
      }
    }

    throw ApiException(
      code: code,
      message: message,
      statusCode: response.statusCode,
      requestId: errorObj?['requestId'] as String? ?? response.headers['x-request-id'],
      purpose: errorObj?['purpose'] as String?,
      retryAfterSeconds: parseRetryAfter(response.headers['retry-after']),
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
  /// The worker's own ledger rows (earnings, payouts, rewards) for a period, newest first.
  Future<Map<String, dynamic>> fetchEarningsTransactions({
    String? period,
    String? startDate,
    String? endDate,
    int? page,
  }) async {
    final queryParams = <String, String>{};
    if (period != null) queryParams['period'] = period;
    if (startDate != null) queryParams['startDate'] = startDate;
    if (endDate != null) queryParams['endDate'] = endDate;
    if (page != null) queryParams['page'] = '$page';
    final uri = Uri.parse(ApiConfig.workerEarningsTransactions)
        .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
    final response = await _get(uri.toString());
    return response as Map<String, dynamic>;
  }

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

  // =========================================================================
  // 5 COMPLETELY NEW OPERATIONAL FEATURES
  // =========================================================================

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

}
