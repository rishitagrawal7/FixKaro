import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../services/storage_service.dart';
import 'api_config.dart';
import 'change_guard.dart';
import 'retry_read.dart';
import 'step_up_coordinator.dart';
import 'upload_content_type.dart';

class ApiException implements Exception {
  final String code;
  final String message;
  final int statusCode;
  final String? requestId;

  /// For a step-up request, what the confirmation is for (BANK, PAYOUT, DELETE)
  final String? purpose;

  /// Seconds from the server's Retry-After header (for example a 503 TRUECALLER_UNAVAILABLE), when it sent one.
  final int? retryAfterSeconds;

  /// A request that changes something got no answer: it may or may not have gone through.
  final bool outcomeUnknown;

  const ApiException({
    required this.code,
    required this.message,
    required this.statusCode,
    this.requestId,
    this.purpose,
    this.retryAfterSeconds,
    this.outcomeUnknown = false,
  });

  @override
  String toString() => 'ApiException [$code] (status $statusCode): $message (requestId: $requestId)';
}

/// No answer (offline, timeout) or a server error: the request may still have gone through.
bool isResultUnknown(Object error) =>
    error is ApiException && (error.statusCode == 0 || error.statusCode == 408 || error.statusCode >= 500);

/// Seconds in a Retry-After header. Only the number form is used; a date, nothing or nonsense gives null.
int? parseRetryAfter(String? value) {
  final seconds = int.tryParse((value ?? '').trim());
  if (seconds == null || seconds < 0) return null;
  return seconds;
}

class ApiClient {
  static final ApiClient instance = ApiClient();
  final http.Client _httpClient;
  final FixKaroStorageService _storage;

  ApiClient({
    http.Client? httpClient,
    FixKaroStorageService? storage,
  })  : _httpClient = httpClient ?? http.Client(),
        _storage = storage ?? FixKaroStorageService.instance;

  static String _generateRequestId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final rand = (now ^ 0x5F3759DF) % 1000000;
    return 'req-flt-$now-$rand';
  }

    Map<String, String> _buildHeaders(Map<String, String>? customHeaders) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'x-request-id': _generateRequestId(),
    };

    headers.addAll(DeviceIdentity.headers(_storage));
    final proof = StepUpCoordinator.activeProof;
    if (proof != null) headers[StepUpCoordinator.proofHeader] = proof;

    final token = _storage.getAccessToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }
    return headers;
  }

  Future<dynamic> get(String url, {Map<String, String>? headers}) async {
    return _sendWithRetry(
      () => _httpClient.get(Uri.parse(url), headers: _buildHeaders(headers)),
      isRead: true,
    );
  }

  /// The whole reply body, for lists whose counts and pagination sit beside `data`.
  Future<dynamic> getEnvelope(String url) async {
    return _sendWithRetry(
      () => _httpClient.get(Uri.parse(url), headers: _buildHeaders(null)),
      envelope: true,
      isRead: true,
    );
  }

  Future<dynamic> post(String url, {Map<String, String>? headers, Object? body}) async {
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _change('POST', url, encodedBody, headers, (sent) => _sendWithRetry(
          () => _httpClient.post(Uri.parse(url), headers: _buildHeaders(sent), body: encodedBody),
          changes: mayHaveChanged(url),
        ));
  }

  Future<dynamic> put(String url, {Map<String, String>? headers, Object? body}) async {
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _change('PUT', url, encodedBody, headers, (sent) => _sendWithRetry(
          () => _httpClient.put(Uri.parse(url), headers: _buildHeaders(sent), body: encodedBody),
          changes: true,
        ));
  }

  Future<dynamic> patch(String url, {Map<String, String>? headers, Object? body}) async {
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _change('PATCH', url, encodedBody, headers, (sent) => _sendWithRetry(
          () => _httpClient.patch(Uri.parse(url), headers: _buildHeaders(sent), body: encodedBody),
          changes: true,
        ));
  }

  Future<dynamic> delete(String url, {Map<String, String>? headers, Object? body}) async {
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _change('DELETE', url, encodedBody, headers, (sent) => _sendWithRetry(
          () => _httpClient.delete(Uri.parse(url), headers: _buildHeaders(sent), body: encodedBody),
          changes: true,
        ));
  }

  /// Every change goes through [ChangeGuard]: one request per double tap, one key per unanswered one.
  Future<dynamic> _change(String method, String url, String? body, Map<String, String>? headers,
      Future<dynamic> Function(Map<String, String>? headers) send) {
    if (!mayHaveChanged(url)) return send(headers);
    final named = headers?.keys.any((k) => k.toLowerCase().contains('idempotency-key')) ?? false;
    return ChangeGuard.run(
      '${FixKaroStorageService.accountOf(_storage.getAccessToken())}|$method|$url',
      '$body|${headers ?? ''}',
      (key) => send(named ? headers : {...?headers, ChangeGuard.header: key}),
    );
  }

  /// Uploads a photo and returns its URL.
  Future<String> uploadFile(String kind, Uint8List bytes, {String? bookingId}) async {
    checkUploadSize(kind, bytes.length);
    final contentType = uploadContentType(bytes);
    final data = await _sendWithRetry(
      () => _httpClient.post(
        ApiConfig.upload(kind, bookingId: bookingId),
        headers: _buildHeaders({'Content-Type': contentType}),
        body: bytes,
      ),
      timeout: ApiConfig.uploadTimeout,
    );
    return (data as Map<String, dynamic>)['url'] as String;
  }

  Future<dynamic> _sendWithRetry(
    Future<http.Response> Function() requestFn, {
    Duration timeout = ApiConfig.requestTimeout,
    bool envelope = false,
    bool isRead = false,
    bool changes = false,
  }) async {
    try {
      final response = isRead ? await sendRead(requestFn, timeout) : await requestFn().timeout(timeout);
      if (response.statusCode == 401) {
        // Attempt automatic refresh if refresh token available
        final refreshed = await _attemptRefreshToken();
        if (refreshed) {
          final retryResponse = await requestFn().timeout(timeout);
          // Still refused with a new token: blocked or deleted, so the session is over
          // A wrong current password is also a 401 and says nothing about the session
          if (retryResponse.statusCode == 401 && _errorCode(retryResponse.body) != 'INVALID_CREDENTIALS') {
            await _storage.clearAuthSession();
            sessionEndCode = _errorCode(retryResponse.body);
            sessionExpired.value++;
          }
          return await _finish(requestFn, retryResponse, timeout, envelope);
        }
      }
      return await _finish(requestFn, response, timeout, envelope);
    } on TimeoutException {
      throw ApiException(
        code: 'NETWORK_TIMEOUT',
        message: 'The request timed out. Please check your internet connection and try again.',
        statusCode: 408,
        outcomeUnknown: changes,
      );
    } on SocketException catch (e) {
      final unknown = changes && !neverSent(e);
      throw ApiException(
        code: unknown ? 'NETWORK_ERROR' : 'NO_INTERNET',
        message: 'Unable to connect to server. Please check your network connection.',
        statusCode: 0,
        outcomeUnknown: unknown,
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        code: 'NETWORK_ERROR',
        message: 'Network communication failure: ${e.message}',
        statusCode: 0,
        outcomeUnknown: changes,
      );
    } on ApiException catch (e) {
      if (!changes || !gatewayLeftUnknown(e.statusCode, e.code)) rethrow;
      throw ApiException(
        code: e.code,
        message: e.message,
        statusCode: e.statusCode,
        requestId: e.requestId,
        outcomeUnknown: true,
      );
    } on FormatException {
      throw const ApiException(
        code: 'INVALID_RESPONSE',
        message: 'Server returned an unparseable response format.',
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
  Future<dynamic> _finish(Future<http.Response> Function() requestFn, http.Response response, Duration timeout, bool envelope) async {
    try {
      return _handleResponse(response, envelope);
    } on ApiException catch (e) {
      if (e.statusCode != 403 || !StepUpCoordinator.isStepUpError(e.code)) rethrow;
      final proof = await StepUpCoordinator.obtain(e.purpose, worker: false);
      if (proof == null) rethrow;
      return _handleResponse(await StepUpCoordinator.withProof(proof, () => requestFn().timeout(timeout)), envelope);
    }
  }

  /// Counts sessions the server has ended, so that screens can ask for a fresh login.
  static final ValueNotifier<int> sessionExpired = ValueNotifier<int>(0);

  /// The server's reason for the last ended session (`ACCOUNT_DISABLED` when the account is blocked).
  static String? sessionEndCode;

  static Future<bool>? _refreshing;

  /// Every request that finds the token expired shares one refresh: the server treats a second
  /// use of the same refresh token as theft and ends the session.
  Future<bool> _attemptRefreshToken() => _refreshing ??= _refreshToken().whenComplete(() => _refreshing = null);

  Future<bool> _refreshToken() async {
    // A guest has no session to end: a 401 then must not raise the signed-out message
    final wasSignedIn = _storage.getAccessToken() != null;
    // Someone else signed in from another tab: this one must not act as them
    if (!await _storage.reloadAuthTokens()) {
      if (wasSignedIn) sessionExpired.value++;
      return false;
    }
    final refreshToken = _storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await _storage.clearAuthSession();
      // Signed out from another tab: this screen must not stay signed in
      if (wasSignedIn) sessionExpired.value++;
      return false;
    }

    final http.Response response;
    try {
      response = await _httpClient
          .post(
            Uri.parse(ApiConfig.refreshToken),
            headers: {'Content-Type': 'application/json', ...DeviceIdentity.headers(_storage)},
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(ApiConfig.requestTimeout);
    } catch (e) {
      // Offline is not logged out: the next request tries again
      debugPrint('ApiClient: Refresh token failed: $e');
      return false;
    }

    if (response.statusCode == 200) {
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>;
        await _storage.saveAuthTokens(
          accessToken: data['accessToken'] as String,
          refreshToken: data['refreshToken'] as String,
        );
        return true;
      } catch (e) {
        debugPrint('ApiClient: Refresh token response was not understood: $e');
      }
    }
    if (response.statusCode < 500 && response.statusCode != 429) {
      await _storage.clearAuthSession();
      sessionEndCode = _errorCode(response.body);
      sessionExpired.value++;
    }
    return false;
  }

  static String? _errorCode(String body) {
    try {
      return ((jsonDecode(body) as Map)['error'] as Map)['code'] as String?;
    } catch (_) {
      return null;
    }
  }

  dynamic _handleResponse(http.Response response, bool envelope) {
    // A file (a bank CSV, say), not JSON: it used to come back as an empty map
    if (response.statusCode == 200 && (response.headers['content-type'] ?? '').startsWith('text/csv')) {
      return utf8.decode(response.bodyBytes);
    }
    Map<String, dynamic> body = {};
    if (response.bodyBytes.isNotEmpty) {
      try {
        final bodyString = utf8.decode(response.bodyBytes);
        body = jsonDecode(bodyString) as Map<String, dynamic>;
      } catch (_) {
        if (response.body.isNotEmpty) {
          try {
            body = jsonDecode(response.body) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    }

    final isSuccess = body['success'] == true || (response.statusCode >= 200 && response.statusCode < 300);

    if (isSuccess) {
      if (!envelope && body.containsKey('data')) {
        return body['data'];
      }
      return body;
    }

    // Process Error Payload
    // Most routes send {error: {code, message}}; a few send {error: 'CODE' or text} and/or {message}
    final rawError = body['error'];
    final errorObj = rawError is Map<String, dynamic> ? rawError : null;
    final code = errorObj?['code'] as String? ?? 'HTTP_${response.statusCode}';
    // Only our own routes say success: false; a framework error page's text is not for the screen
    final ours = body['success'] == false;
    String message = errorObj?['message'] as String? ??
        (ours && body['message'] is String ? body['message'] as String : null) ??
        (ours && rawError is String ? rawError : null) ??
        'Request failed with status code ${response.statusCode}';
    final requestId = errorObj?['requestId'] as String? ?? response.headers['x-request-id'];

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
      requestId: requestId,
      purpose: errorObj?['purpose'] as String?,
      retryAfterSeconds: parseRetryAfter(response.headers['retry-after']),
    );
  }
}
