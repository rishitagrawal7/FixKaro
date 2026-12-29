import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FixKaroStorageService {
  FixKaroStorageService._internal();

  static final FixKaroStorageService instance = FixKaroStorageService._internal();

  SharedPreferences? _prefs;
  FlutterSecureStorage? _secureStorage;
  final Map<String, String> _memoryCache = {};

  @visibleForTesting
  void setSecureStorageForTesting(FlutterSecureStorage? storage) {
    _secureStorage = storage;
  }

  @visibleForTesting
  void setPrefsForTesting(SharedPreferences? prefs) {
    _prefs = prefs;
  }

  Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('FixKaroStorageService: SharedPreferences fallback to memory: $e');
    }

    if (!kIsWeb) {
      _secureStorage ??= const FlutterSecureStorage(
        aOptions: AndroidOptions(
          resetOnError: true,
        ),
      );
    }

    if (!kIsWeb && _secureStorage != null) {
      try {
        final legacyAccess = _prefs?.getString(keyAccessToken);
        final legacyRefresh = _prefs?.getString(keyRefreshToken);

        if (legacyAccess != null && legacyAccess.isNotEmpty) {
          await _secureStorage!.write(key: keyAccessToken, value: legacyAccess);
          await _prefs?.remove(keyAccessToken);
        }
        if (legacyRefresh != null && legacyRefresh.isNotEmpty) {
          await _secureStorage!.write(key: keyRefreshToken, value: legacyRefresh);
          await _prefs?.remove(keyRefreshToken);
        }

        final secureAccess = await _secureStorage!.read(key: keyAccessToken);
        if (secureAccess != null && secureAccess.isNotEmpty) {
          _memoryCache[keyAccessToken] = secureAccess;
        }
        final secureRefresh = await _secureStorage!.read(key: keyRefreshToken);
        if (secureRefresh != null && secureRefresh.isNotEmpty) {
          _memoryCache[keyRefreshToken] = secureRefresh;
        }
      } catch (e) {
        debugPrint('FixKaroStorageService: secureStorage init error: $e');
      }
    } else {
      final access = _prefs?.getString(keyAccessToken);
      if (access != null && access.isNotEmpty) {
        _memoryCache[keyAccessToken] = access;
      }
      final refresh = _prefs?.getString(keyRefreshToken);
      if (refresh != null && refresh.isNotEmpty) {
        _memoryCache[keyRefreshToken] = refresh;
      }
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
    _storedIsSomeoneElses = false;
    _memoryCache[keyAccessToken] = accessToken;
    _memoryCache[keyRefreshToken] = refreshToken;

    if (!kIsWeb && _secureStorage != null) {
      try {
        await _secureStorage!.write(key: keyAccessToken, value: accessToken);
        await _secureStorage!.write(key: keyRefreshToken, value: refreshToken);
      } catch (e) {
        debugPrint('FixKaroStorageService: saveAuthTokens secure storage error: $e');
      }
      if (_prefs != null) {
        await _prefs!.remove(keyAccessToken);
        await _prefs!.remove(keyRefreshToken);
      }
    } else {
      await setString(keyAccessToken, accessToken);
      await setString(keyRefreshToken, refreshToken);
    }
  }

  String? getAccessToken() => _memoryCache[keyAccessToken] ?? _sharedToken(keyAccessToken);
  String? getRefreshToken() => _memoryCache[keyRefreshToken] ?? _sharedToken(keyRefreshToken);

  /// The browser's stored token, unless it belongs to someone who signed in from another tab.
  String? _sharedToken(String key) => kIsWeb && !_storedIsSomeoneElses ? getString(key) : null;

  /// The account a token belongs to (stays the same across refreshes); the token itself if unreadable.
  static String accountOf(String? token) => token == null ? '' : '${_subject(token) ?? token}';

  /// Lets a test on the VM stand in for a browser.
  @visibleForTesting
  static bool? debugSharedTabs;

  /// Browser tabs share one stored session: pick up what another tab saved, or that it
  /// signed out. False when another person has signed in there.
  Future<bool> reloadAuthTokens() async {
    if (!(debugSharedTabs ?? (kIsWeb || _secureStorage == null)) || _prefs == null) return true;
    // Once another person has taken the stored session, this tab stays out until it signs in itself
    if (_storedIsSomeoneElses) return false;
    await _prefs!.reload();
    final mine = _memoryCache[keyAccessToken];
    final stored = _prefs!.getString(keyAccessToken);
    if (stored != null && mine != null && _subject(stored) != _subject(mine)) {
      _storedIsSomeoneElses = true;
      return false;
    }
    for (final key in [keyAccessToken, keyRefreshToken]) {
      final value = _prefs!.getString(key);
      value == null ? _memoryCache.remove(key) : _memoryCache[key] = value;
    }
    return true;
  }

  /// Whose token this is (the JWT `sub`), or null when it cannot be read.
  static Object? _subject(String token) {
    try {
      final body = token.split('.')[1];
      return (jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(body)))) as Map)['sub'];
    } catch (_) {
      return null;
    }
  }

  Future<void> setSecureValue(String key, String value) async {
    _memoryCache[key] = value;
    if (!kIsWeb && _secureStorage != null) {
      try {
        await _secureStorage!.write(key: key, value: value);
      } catch (_) {}
    } else {
      await setString(key, value);
    }
  }

  Future<String?> getSecureValue(String key) async {
    if (_memoryCache.containsKey(key)) return _memoryCache[key];
    if (!kIsWeb && _secureStorage != null) {
      try {
        final v = await _secureStorage!.read(key: key);
        if (v != null) _memoryCache[key] = v;
        return v;
      } catch (_) {}
    }
    return getString(key);
  }

  Future<void> removeSecureValue(String key) async {
    _memoryCache.remove(key);
    if (!kIsWeb && _secureStorage != null) {
      try {
        await _secureStorage!.delete(key: key);
      } catch (_) {}
    }
    await remove(key);
  }

  /// Set while what is stored belongs to someone who signed in from another tab.
  bool _storedIsSomeoneElses = false;

  Future<void> clearAuthSession() async {
    _memoryCache.remove(keyAccessToken);
    _memoryCache.remove(keyRefreshToken);
    _memoryCache.remove(keyUserData);
    // Ending this tab's session must not sign the other person out
    // (however many times the clean-up runs, until this tab signs in again)
    if (_storedIsSomeoneElses) return;

    if (!kIsWeb && _secureStorage != null) {
      try {
        await _secureStorage!.delete(key: keyAccessToken);
        await _secureStorage!.delete(key: keyRefreshToken);
      } catch (e) {
        debugPrint('FixKaroStorageService: clearAuthSession secure storage error: $e');
      }
    }

    if (_prefs != null) {
      await _prefs!.remove(keyAccessToken);
      await _prefs!.remove(keyRefreshToken);
      await _prefs!.remove(keyUserData);
    }
  }
}
