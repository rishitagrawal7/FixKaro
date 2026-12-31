import 'dart:async';

import '../services/localization_service.dart';
import 'api_client.dart';

/// Server error codes a customer can meet, with the text key that explains each one.
const _known = {
  'PENDING_APP_CONFIRM': 'err_confirm_in_app',
  'PHONE_REGISTERED_AS_WORKER': 'err_phone_is_worker',
  'PAST_DATE_NOT_ALLOWED': 'err_past_date',
  'SLOT_UNAVAILABLE': 'err_slot_taken',
  'SLOT_CONFLICT': 'err_slot_taken',
  'SERVICE_AREA_NOT_SERVICEABLE': 'err_not_serviceable',
  'AREA_NOT_SERVICEABLE': 'err_not_serviceable',
  'AREA_TEMPORARILY_UNAVAILABLE': 'err_not_serviceable',
  'SERVICE_TEMPORARILY_UNAVAILABLE': 'err_service_paused',
  'MIN_ORDER_NOT_MET': 'err_coupon_min_order',
  'COUPON_NOT_FOUND': 'err_coupon_invalid',
  'COUPON_EXPIRED': 'err_coupon_invalid',
  'COUPON_INACTIVE': 'err_coupon_invalid',
  'COUPON_NOT_STARTED': 'err_coupon_invalid',
  'COUPON_NOT_APPLICABLE': 'err_coupon_invalid',
  'COUPON_UNAVAILABLE': 'err_coupon_invalid',
  'COUPON_LIMIT_REACHED': 'err_coupon_used_up',
  'COUPON_EXHAUSTED': 'err_coupon_used_up',
  'COUPON_FIRST_ORDER_ONLY': 'err_coupon_first_order',
  'ALREADY_PAID': 'err_already_paid',
  'BOOKING_ALREADY_CANCELLED': 'err_already_cancelled',
  'CANCELLATION_NOT_ALLOWED': 'err_cannot_cancel',
  'RESCHEDULE_NOT_ALLOWED': 'err_cannot_reschedule',
  'INVALID_BOOKING_STATE': 'err_booking_changed',
  'INVALID_STATUS_TRANSITION': 'err_booking_changed',
  'TERMINAL_JOB_STATE': 'err_booking_closed',
  'REPLAYED_BOOKING_CLOSED': 'err_replayed_booking_closed',
  'BOOKING_MAY_EXIST': 'err_booking_may_exist',
  'DUPLICATE_REVIEW': 'err_already_reviewed',
  'DUPLICATE_CLAIM': 'err_already_claimed',
  'DUPLICATE_DISPUTE': 'err_already_reported',
  'WARRANTY_EXPIRED': 'err_warranty_expired',
  'SELF_REFERRAL': 'err_self_referral',
  'ALREADY_APPLIED': 'err_referral_used',
  'INVALID_CODE': 'err_referral_invalid',
  'OTP_EXPIRED_OR_INVALID': 'err_wrong_otp',
  'OTP_ALREADY_USED': 'err_wrong_otp',
  'MAX_ATTEMPTS_EXCEEDED': 'err_too_many_tries',
  'TOO_MANY_REQUESTS': 'err_too_many_tries',
  'RATE_LIMIT_EXCEEDED': 'err_too_many_tries',
  'OTP_SEND_FAILED': 'err_otp_not_sent',
  'DAILY_OTP_LIMIT': 'err_daily_otp_limit',
  'ACTIVE_BOOKINGS_EXIST': 'err_active_bookings',
  'OPEN_COMPLAINT': 'err_open_complaint',
  'REFUND_PENDING': 'err_refund_pending',
  'CASH_DUE': 'err_cash_due',
  'ACCOUNT_DISABLED': 'err_account_blocked',
  'CUSTOMER_BLOCKED': 'err_account_blocked',
  'INVALID_FILE': 'err_bad_file',
  'UNSUPPORTED_FILE': 'err_bad_file',
  'FILE_TOO_LARGE': 'err_photo_too_large',
  'PHOTO_UNREADABLE': 'err_photo_unreadable',
  'INVALID_FILE_TYPE': 'err_bad_file',
  'UNAUTHORIZED': 'err_signed_out',
  'INVALID_TOKEN': 'err_signed_out',
  'INVALID_REFRESH_TOKEN': 'err_signed_out',
  'COD_SUSPENDED': 'err_cash_paused',
  'COUPONS_SUSPENDED': 'err_coupons_paused',
  'BOOKINGS_SUSPENDED': 'err_service_paused',
  'MAINTENANCE_MODE_ACTIVE': 'err_service_paused',
};

/// A short, plain message for an error, in the customer's language. Never the server's own text,
/// which is English and sometimes technical.
String userMessage(Object error, {String fallbackKey = 'err_generic'}) {
  if (error is TimeoutException) return tr('err_offline');
  if (error is ApiException) {
    // Never "try again" for something that may already have happened
    if (error.outcomeUnknown) return tr('err_result_unknown');
    final key = _known[error.code];
    if (key != null) return tr(key);
    if (error.statusCode == 0 || error.statusCode == 408 || error.code == 'NETWORK_ERROR' || error.code == 'NO_INTERNET') {
      return tr('err_offline');
    }
    if (error.statusCode >= 500) return tr('err_server');
  }
  return tr(fallbackKey);
}
