import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/core/auth/application/auth_controller.dart';
import 'package:barber_osbao/packages/core/storage/pref_helper.dart';

final dioClientProvider = Provider<DioClient>((ref) {
  final helper = ref.watch(prefHelperProvider);
  return DioClient(
    prefHelper: helper,
    // Sessão encerrada de vez (refresh recusado, senha/perfil alterados, usuário excluído): volta ao login
    onUnauthorized: () {
      final current = ref.read(authControllerProvider).value;
      if (current != null) {
        ref.read(authControllerProvider.notifier).logout();
      }
    },
  );
});

class DioClient {
  final Dio _dio;
  // Sem interceptors: usado só para /auth/refresh e /auth/logout, evita recursão
  final Dio _authDio;
  final PrefHelper? _prefHelper;
  final void Function()? _onUnauthorized;
  bool _handlingUnauthorized = false;

  /// Renovação em andamento, compartilhada por todas as requisições que levaram 401 juntas.
  Future<bool?>? _refreshing;
  static const String _refreshedKey = 'session_refreshed';

  /// GETs que falham por rede/timeout/gateway são repetidos com espera crescente.
  /// Cobre o cold start do Render (o primeiro request pode levar 30-50 s).
  static const int _maxRetries = 2;
  static const String _retryKey = 'retry_attempt';

  static const String _baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://barberosbao-api.onrender.com',
  );

  static BaseOptions _options() => BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 40),
        sendTimeout: const Duration(seconds: 20),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

  DioClient({
    PrefHelper? prefHelper,
    void Function()? onUnauthorized,
    @visibleForTesting HttpClientAdapter? adapter,
  })  : _prefHelper = prefHelper,
        _onUnauthorized = onUnauthorized,
        _dio = Dio(_options()),
        _authDio = Dio(_options()) {
    if (adapter != null) {
      _dio.httpClientAdapter = adapter;
      _authDio.httpClientAdapter = adapter;
    }
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _prefHelper?.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          if (_isRetryable(e)) {
            final attempt = (e.requestOptions.extra[_retryKey] as int? ?? 0) + 1;
            e.requestOptions.extra[_retryKey] = attempt;
            await Future<void>.delayed(Duration(seconds: 2 * attempt));
            try {
              final response = await _dio.fetch<dynamic>(e.requestOptions);
              return handler.resolve(response);
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          }

          if (_isAuthFailure(e)) {
            // Access token vencido: renova uma vez e repete a requisição original
            final options = e.requestOptions;
            final refreshed = options.extra[_refreshedKey] == true
                ? false
                : await _refreshSession();
            if (refreshed == true) {
              options.extra[_refreshedKey] = true;
              try {
                final response = await _dio.fetch<dynamic>(options);
                return handler.resolve(response);
              } on DioException catch (retryError) {
                return handler.next(retryError);
              }
            }
            // null = servidor inacessível: mantém a sessão e devolve o erro original
            if (refreshed == false) _triggerUnauthorized();
          }
          return handler.next(e);
        },
      ),
    );
  }

  bool _isRetryable(DioException e) {
    final options = e.requestOptions;
    if (options.method.toUpperCase() != 'GET') return false;
    final attempt = options.extra[_retryKey] as int? ?? 0;
    if (attempt >= _maxRetries) return false;

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode ?? 0;
        return status == 502 || status == 503 || status == 504;
      default:
        return false;
    }
  }

  /// 401 de uma chamada autenticada fora de /auth (no login, 401 é só "senha errada").
  bool _isAuthFailure(DioException e) {
    if (e.response?.statusCode != 401) return false;
    final options = e.requestOptions;
    if (options.path.startsWith('/auth/') && options.path != '/auth/me') return false;
    return options.headers['Authorization'] != null;
  }

  /// Troca o refresh token por um par novo.
  /// true = renovado; false = sessão encerrada (sem refresh token ou servidor
  /// recusou); null = falha de rede/servidor, que não derruba a sessão.
  Future<bool?> _refreshSession() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool?> _doRefresh() async {
    final helper = _prefHelper;
    final refreshToken = helper?.getRefreshToken();
    if (helper == null || refreshToken == null || refreshToken.isEmpty) {
      return false;
    }
    try {
      final response = await _authDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = response.data;
      final token = data?['token'];
      final newRefresh = data?['refreshToken'];
      if (token is! String || newRefresh is! String) return false;
      // Outra renovação pode ter encerrado a sessão enquanto esperávamos
      if (helper.getRefreshToken() != refreshToken) {
        return helper.getToken() != null;
      }
      await helper.setToken(token);
      await helper.setRefreshToken(newRefresh);
      return true;
    } on DioException catch (e) {
      return e.response?.statusCode == 401 ? false : null;
    } catch (_) {
      return null;
    }
  }

  /// Logout no servidor (melhor esforço: erros são ignorados).
  Future<void> revokeSession(String refreshToken) async {
    try {
      await _authDio.post<void>(
        '/auth/logout',
        data: {'refreshToken': refreshToken},
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
    } catch (_) {}
  }

  void _triggerUnauthorized() {
    if (_handlingUnauthorized || _onUnauthorized == null) return;
    _handlingUnauthorized = true;
    Future<void>.microtask(() {
      try {
        _onUnauthorized();
      } finally {
        _handlingUnauthorized = false;
      }
    });
  }

  Dio get dio => _dio;
}
