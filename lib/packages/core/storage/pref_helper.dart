import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferências do app + tokens de sessão (access token curto e refresh token).
///
/// No Android/iOS o token fica no armazenamento seguro do sistema
/// (Keystore/Keychain), e não em SharedPreferences (arquivo XML/plist legível
/// em aparelho com root ou backup). Na web e no desktop continua em
/// SharedPreferences.
///
/// O token fica também em memória, então [getToken] segue síncrono para o
/// interceptor do Dio. Chame [warmUp] uma vez no startup, antes do runApp.
class PrefHelper {
  final SharedPreferences _prefs;
  final FlutterSecureStorage? _secure;
  String? _tokenCache;
  String? _refreshCache;

  PrefHelper(this._prefs, {FlutterSecureStorage? secureStorage})
      : _secure = secureStorage {
    // Sem warmUp (ex.: testes), começa pelo valor legado
    _tokenCache = _prefs.getString(_keyToken);
    _refreshCache = _prefs.getString(_keyRefresh);
  }

  static const String _keyTheme = 'theme';
  static const String _keyUser = 'logged_user';
  static const String _keyToken = 'auth_token';
  static const String _keyRefresh = 'refresh_token';

  /// Usa armazenamento seguro só onde ele protege de fato (mobile).
  static bool get supportsSecureStorage =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<PrefHelper> create(SharedPreferences prefs) async {
    final helper = PrefHelper(
      prefs,
      secureStorage: supportsSecureStorage ? const FlutterSecureStorage() : null,
    );
    await helper.warmUp();
    return helper;
  }

  /// Carrega os tokens para a memória e migra tokens antigos de SharedPreferences.
  Future<void> warmUp() async {
    _tokenCache = await _readSecret(_keyToken);
    _refreshCache = await _readSecret(_keyRefresh);
  }

  Future<String?> _readSecret(String key) async {
    final secure = _secure;
    if (secure == null) return _prefs.getString(key);
    try {
      var value = await secure.read(key: key);
      final legacy = _prefs.getString(key);
      if (legacy != null) {
        if (value == null) {
          await secure.write(key: key, value: legacy);
          value = legacy;
        }
        await _prefs.remove(key);
      }
      return value;
    } catch (_) {
      // Keystore indisponível (aparelho com problema): segue com o valor legado
      return _prefs.getString(key);
    }
  }

  Future<void> _writeSecret(String key, String value) async {
    final secure = _secure;
    if (secure != null) {
      try {
        await secure.write(key: key, value: value);
        await _prefs.remove(key);
        return;
      } catch (_) {
        // cai para SharedPreferences abaixo
      }
    }
    await _prefs.setString(key, value);
  }

  String getTheme() {
    return _prefs.getString(_keyTheme) ?? 'dark';
  }

  Future<void> setTheme(String theme) async {
    await _prefs.setString(_keyTheme, theme);
  }

  String? getUserJson() {
    return _prefs.getString(_keyUser);
  }

  Future<void> setUserJson(String userJson) async {
    await _prefs.setString(_keyUser, userJson);
  }

  String? getToken() => _tokenCache;

  Future<void> setToken(String token) async {
    _tokenCache = token;
    await _writeSecret(_keyToken, token);
  }

  String? getRefreshToken() => _refreshCache;

  Future<void> setRefreshToken(String refreshToken) async {
    _refreshCache = refreshToken;
    await _writeSecret(_keyRefresh, refreshToken);
  }

  Future<void> clearAuth() async {
    _tokenCache = null;
    _refreshCache = null;
    await _prefs.remove(_keyUser);
    await _prefs.remove(_keyToken);
    await _prefs.remove(_keyRefresh);
    try {
      await _secure?.delete(key: _keyToken);
      await _secure?.delete(key: _keyRefresh);
    } catch (_) {}
  }

  Future<void> clearAll() async {
    _tokenCache = null;
    _refreshCache = null;
    await _prefs.clear();
    try {
      await _secure?.deleteAll();
    } catch (_) {}
  }
}
