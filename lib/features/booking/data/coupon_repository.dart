import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../domain/coupon_model.dart';

class CouponRepository {
  CouponRepository._internal();

  static final CouponRepository instance = CouponRepository._internal();

  List<CouponModel> _cachedCoupons = [];
  List<CouponModel> get cachedCoupons => List.unmodifiable(_cachedCoupons);

  /// Fetches live, active coupons directly from the backend.
  Future<List<CouponModel>> fetchCoupons({ApiClient? apiClient}) async {
    final client = apiClient ?? ApiClient();
    try {
      final response = await client.get(ApiConfig.coupons);
      final list = (response is Map<String, dynamic> && response.containsKey('data'))
          ? response['data'] as List<dynamic>
          : (response is List<dynamic> ? response : <dynamic>[]);

      _cachedCoupons = list
          .whereType<Map<String, dynamic>>()
          .map((json) => CouponModel.fromJson(json))
          .toList();

      return _cachedCoupons;
    } catch (e) {
      debugPrint('[CouponRepository] fetchCoupons error: $e');
      return _cachedCoupons;
    }
  }

  /// Synchronously returns cached active coupons (populated after fetchCoupons).
  List<CouponModel> getAvailableCoupons() {
    final now = DateTime.now();
    return List.unmodifiable(_cachedCoupons.where((c) => c.expiryDate.isAfter(now)));
  }

  /// Validates the coupon with the backend server.
  /// Enforces server-authoritative discount calculation — client values are never trusted.
  Future<CouponValidationResult> validateCoupon(
    String code,
    double subtotal, {
    ApiClient? apiClient,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      return const CouponValidationResult(
        isValid: false,
        message: 'Please enter a valid coupon code.',
      );
    }

    final client = apiClient ?? ApiClient();
    try {
      final response = await client.post(
        ApiConfig.validateCoupon,
        body: {
          'code': cleanCode,
          'orderAmount': subtotal,
        },
      );

      final data = (response is Map<String, dynamic> && response.containsKey('data'))
          ? response['data'] as Map<String, dynamic>
          : (response is Map<String, dynamic> ? response : <String, dynamic>{});

      final bool isValid = data['isValid'] == true;
      final double discountAmount = (data['discountAmount'] as num?)?.toDouble() ?? 0.0;
      final String message = data['message'] as String? ?? 'Coupon applied!';
      CouponModel? couponModel;

      if (data['coupon'] is Map<String, dynamic>) {
        couponModel = CouponModel.fromJson(data['coupon'] as Map<String, dynamic>);
      } else {
        // Fallback to cached coupon metadata if available
        couponModel = _cachedCoupons.where((c) => c.code.toUpperCase() == cleanCode).firstOrNull;
      }

      return CouponValidationResult(
        isValid: isValid,
        coupon: couponModel,
        discountAmount: discountAmount,
        message: message,
      );
    } on ApiException catch (e) {
      debugPrint('[CouponRepository] ApiException validating coupon: ${e.message}');
      return CouponValidationResult(
        isValid: false,
        message: e.message.isNotEmpty ? e.message : 'Coupon $cleanCode is invalid or has expired.',
      );
    } catch (e) {
      debugPrint('[CouponRepository] Generic error validating coupon: $e');
      final errStr = e.toString();
      final userMessage = (errStr.contains('SocketException') || errStr.contains('Connection') || errStr.contains('network'))
          ? 'Network error. Please check your internet connection and try again.'
          : (errStr.contains('COUPON_NOT_FOUND') || errStr.contains('invalid'))
              ? 'Coupon code \'$cleanCode\' is invalid.'
              : (errStr.contains('COUPON_EXPIRED') || errStr.contains('expired'))
                  ? 'Coupon code \'$cleanCode\' has expired.'
                  : (errStr.contains('MIN_ORDER_NOT_MET'))
                      ? 'Minimum order amount not met for this coupon.'
                      : 'Unable to apply coupon. Please try again.';

      return CouponValidationResult(
        isValid: false,
        message: userMessage,
      );
    }
  }
}
