import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class SupportConfig {
  SupportConfig._();

  static const String supportPhone = String.fromEnvironment('SUPPORT_PHONE', defaultValue: '+9118003495276');
  static const String supportPhoneDisplay = String.fromEnvironment('SUPPORT_PHONE_DISPLAY', defaultValue: '1800-349-5276');
  static const String supportWhatsapp = String.fromEnvironment('SUPPORT_WHATSAPP', defaultValue: '+919876543210');
  static const String supportWhatsappDisplay = String.fromEnvironment('SUPPORT_WHATSAPP_DISPLAY', defaultValue: '+91 98765 43210');
  static const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@fixkaro.in');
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
