class WorkerValidators {
  WorkerValidators._();

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your full name';
    if (trimmed.length < 2) return 'Name must be at least 2 characters';
    return null;
  }

  static String? validateMobile(String? value) {
    final digits = _digitsOnly(value);
    if (digits.isEmpty) return 'Please enter your mobile number';
    if (digits.length != 10) return 'Enter a valid 10-digit mobile number';
    if (!RegExp(r'^[6-9]').hasMatch(digits)) {
      return 'Enter a valid Indian mobile number';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your email address';
    if (!RegExp(r'^[\w\.\-\+]+@[\w\-]+\.[a-zA-Z]{2,}$').hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? validateOtp(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter the OTP';
    if (trimmed.length != 6 || !RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter the 6-digit OTP';
    }
    return null;
  }

  static String? validateAddress(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your address';
    if (trimmed.length < 5) return 'Address is too short';
    return null;
  }

  static String? validateCity(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your city';
    return null;
  }

  static String? validatePincode(String? value) {
    final digits = _digitsOnly(value);
    if (digits.isEmpty) return 'Please enter your pincode';
    if (digits.length != 6) return 'Enter a valid 6-digit pincode';
    return null;
  }

  static String? validateDateOfBirth(DateTime? value) {
    if (value == null) return 'Please select your date of birth';
    final now = DateTime.now();
    final age = now.year - value.year -
        ((now.month < value.month ||
                (now.month == value.month && now.day < value.day))
            ? 1
            : 0);
    if (age < 18) return 'You must be at least 18 years old';
    if (age > 70) return 'Please enter a valid date of birth';
    return null;
  }

  static String? validateGender(String? value) {
    if (value == null || value.isEmpty) return 'Please select your gender';
    return null;
  }

  static String? validateServices(List<String> services) {
    if (services.isEmpty) return 'Please select at least one service';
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
