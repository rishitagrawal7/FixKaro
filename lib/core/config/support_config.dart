import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_config_service.dart';

class SupportConfig {
  SupportConfig._();

  static const String _phone = String.fromEnvironment('SUPPORT_PHONE');
  static const String _whatsapp = String.fromEnvironment('SUPPORT_WHATSAPP');
  static const String _email = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@fixkaro.in');

  /// What admin has published, else what the app was built with. Empty hides the contact.
  static String _published(String key, String fallback) {
    final support = AppConfigService.instance.currentConfig?['support'];
    final value = support is Map ? support[key]?.toString().trim() ?? '' : '';
    return value.isEmpty ? fallback : value;
  }

  static String get supportPhone => _published('phone', _phone);
  static String get supportPhoneDisplay => supportPhone;
  static String get supportWhatsapp => _published('whatsapp', _whatsapp);
  static String get supportWhatsappDisplay => supportWhatsapp;
  static String get supportEmail => _published('email', _email);
  static const String supportHours = String.fromEnvironment('SUPPORT_HOURS', defaultValue: '8:00 AM – 9:00 PM IST (Mon-Sun)');
  static const bool is24x7 = bool.fromEnvironment('SUPPORT_24X7', defaultValue: false);
}

class SupportService {
  SupportService._();

  static Future<bool> launchCall() async {
    final phone = SupportConfig.supportPhone.trim();
    if (phone.isEmpty) return false;
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri);
      }
    } catch (e) {
      debugPrint('SupportService: launchCall error: $e');
    }
    return false;
  }

  static Future<bool> launchWhatsapp() async {
    final raw = SupportConfig.supportWhatsapp.trim();
    if (raw.isEmpty) return false;
    final cleanDigits = raw.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('https://wa.me/$cleanDigits');
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('SupportService: launchWhatsapp error: $e');
    }
    return false;
  }

  static Future<bool> launchEmail({String? subject}) async {
    final email = SupportConfig.supportEmail.trim();
    if (email.isEmpty) return false;
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      query: subject != null ? 'subject=${Uri.encodeComponent(subject)}' : null,
    );
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri);
      }
    } catch (e) {
      debugPrint('SupportService: launchEmail error: $e');
    }
    return false;
  }
}
