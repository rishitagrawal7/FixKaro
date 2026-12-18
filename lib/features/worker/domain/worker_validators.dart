import '../../../core/services/localization_service.dart';

class WorkerValidators {
  WorkerValidators._();

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return tr('worker.validators.name_required');
    if (trimmed.length < 2) return tr('worker.validators.name_short');
    return null;
  }

  static String? validateMobile(String? value) {
    final digits = _digitsOnly(value);
    if (digits.isEmpty) return tr('worker.validators.mobile_required');
    if (digits.length != 10) return tr('worker.validators.mobile_10');
    if (!RegExp(r'^[6-9]').hasMatch(digits)) {
      return tr('worker.validators.mobile_indian');
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return tr('worker.validators.email_required');
    if (!RegExp(r'^[\w\.\-\+]+@[\w\-]+\.[a-zA-Z]{2,}$').hasMatch(trimmed)) {
      return tr('worker.validators.email_invalid');
    }
    return null;
  }

  static String? validateOtp(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return tr('worker.validators.otp_required');
    if (trimmed.length != 6 || !RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return tr('worker.validators.otp_6');
    }
    return null;
  }

  static String? validateAddress(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return tr('worker.validators.address_required');
    if (trimmed.length < 5) return tr('worker.validators.address_short');
    return null;
  }

  static String? validateCity(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return tr('worker.validators.city_required');
    return null;
  }

  static String? validatePincode(String? value) {
    final digits = _digitsOnly(value);
    if (digits.isEmpty) return tr('worker.validators.pincode_required');
    if (digits.length != 6) return tr('worker.validators.pincode_6');
    return null;
  }

  static String? validateDateOfBirth(DateTime? value) {
    if (value == null) return tr('worker.validators.dob_required');
    final now = DateTime.now();
    final age = now.year - value.year -
        ((now.month < value.month ||
                (now.month == value.month && now.day < value.day))
            ? 1
            : 0);
    if (age < 18) return tr('worker.validators.age_min');
    if (age > 70) return tr('worker.validators.dob_invalid');
    return null;
  }

  static String? validateGender(String? value) {
    if (value == null || value.isEmpty) return tr('worker.validators.gender_required');
    return null;
  }

  static String? validateServices(List<String> services) {
    if (services.isEmpty) return tr('worker.validators.services_required');
    return null;
  }

  static String formatMobile(String value) {
    final digits = _digitsOnly(value);
    if (digits.length == 10) return '+91 $digits';
    return value.trim();
  }

  static String _digitsOnly(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    return digits;
  }
}
