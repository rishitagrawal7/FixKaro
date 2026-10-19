import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FixKaroStorageService {
  FixKaroStorageService._internal();

  static final FixKaroStorageService instance = FixKaroStorageService._internal();

  SharedPreferences? _prefs;
  final Map<String, String> _memoryCache = {};

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('FixKaroStorageService: SharedPreferences fallback to memory: $e');
    }
  }

  Future<bool> setString(String key, String value) async {
    _memoryCache[key] = value;
    if (_prefs != null) {
      return await _prefs!.setString(key, value);
    }
    return true;
  }

  String? getString(String key) {
    try {
      if (_prefs != null && _prefs!.containsKey(key)) {
        final dynamic val = _prefs!.get(key);
        if (val is String) return val;
        if (val is Map) return jsonEncode(val);
        return val?.toString();
      }
    } catch (e) {
      debugPrint('FixKaroStorageService: getString error for key $key: $e');
    }
    return _memoryCache[key];
  }

  Future<bool> setJson(String key, Map<String, dynamic> jsonMap) async {
    final encoded = jsonEncode(jsonMap);
    return await setString(key, encoded);
  }

  Map<String, dynamic>? getJson(String key) {
    try {
      if (_prefs != null && _prefs!.containsKey(key)) {
        final dynamic raw = _prefs!.get(key);
        if (raw is Map) return Map<String, dynamic>.from(raw);
        if (raw is String && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (e) {
      debugPrint('FixKaroStorageService: Error getting JSON for key $key: $e');
    }
    final str = getString(key);
    if (str != null && str.isNotEmpty) {
      try {
        final decoded = jsonDecode(str);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (e) {
        debugPrint('FixKaroStorageService: Error decoding JSON for key $key: $e');
      }
    }
    return null;
  }

  Future<bool> setJsonList(String key, List<Map<String, dynamic>> list) async {
    final encoded = jsonEncode(list);
    return await setString(key, encoded);
  }

  List<Map<String, dynamic>>? getJsonList(String key) {
    final str = getString(key);
    if (str != null && str.isNotEmpty) {
      try {
        final decoded = jsonDecode(str) as List<dynamic>;
        return decoded.map((item) => item as Map<String, dynamic>).toList();
      } catch (e) {
        debugPrint('FixKaroStorageService: Error decoding JSON list for key $key: $e');
      }
    }
    return null;
  }

  Future<bool> remove(String key) async {
    _memoryCache.remove(key);
    if (_prefs != null) {
      return await _prefs!.remove(key);
    }
    return true;
  }

  // Token & Auth Keys
  static const String keyAccessToken = 'auth_access_token';
  static const String keyRefreshToken = 'auth_refresh_token';
  static const String keyUserData = 'auth_user_data';
  static const String keyCustomerWebActiveRoute = 'customer_web_active_route';

  Future<void> saveAuthTokens({required String accessToken, required String refreshToken}) async {
    await setString(keyAccessToken, accessToken);
    await setString(keyRefreshToken, refreshToken);
  }

  String? getAccessToken() => getString(keyAccessToken);
  String? getRefreshToken() => getString(keyRefreshToken);

  Future<void> clearAuthSession() async {
    await remove(keyAccessToken);
    await remove(keyRefreshToken);
    await remove(keyUserData);
  }
}
