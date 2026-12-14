import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferências do app + token de sessão.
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

  PrefHelper(this._prefs, {FlutterSecureStorage? secureStorage})
      : _secure = secureStorage {
    // Sem warmUp (ex.: testes), começa pelo valor legado
    _tokenCache = _prefs.getString(_keyToken);
  }

  static const String _keyTheme = 'theme';
  static const String _keyUser = 'logged_user';
  static const String _keyToken = 'auth_token';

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

  /// Carrega o token para a memória e migra um token antigo de SharedPreferences.
  Future<void> warmUp() async {
    final secure = _secure;
    if (secure == null) {
      _tokenCache = _prefs.getString(_keyToken);
      return;
    }
    try {
      _tokenCache = await secure.read(key: _keyToken);
      final legacy = _prefs.getString(_keyToken);
      if (legacy != null) {
        if (_tokenCache == null) {
          await secure.write(key: _keyToken, value: legacy);
          _tokenCache = legacy;
        }
        await _prefs.remove(_keyToken);
      }
    } catch (_) {
      // Keystore indisponível (aparelho com problema): segue com o valor legado
      _tokenCache = _prefs.getString(_keyToken);
    }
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
    final secure = _secure;
    if (secure != null) {
      try {
        await secure.write(key: _keyToken, value: token);
        await _prefs.remove(_keyToken);
        return;
      } catch (_) {
        // cai para SharedPreferences abaixo
      }
    }
    await _prefs.setString(_keyToken, token);
  }

  Future<void> clearAuth() async {
    _tokenCache = null;
    await _prefs.remove(_keyUser);
    await _prefs.remove(_keyToken);
    try {
      await _secure?.delete(key: _keyToken);
    } catch (_) {}
  }

  Future<void> clearAll() async {
    _tokenCache = null;
    await _prefs.clear();
    try {
      await _secure?.deleteAll();
    } catch (_) {}
  }
}
