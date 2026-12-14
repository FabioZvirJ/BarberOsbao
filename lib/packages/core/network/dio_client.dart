import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:barber_osbao/packages/core/auth/application/auth_controller.dart';
import 'package:barber_osbao/packages/core/storage/pref_helper.dart';

final dioClientProvider = Provider<DioClient>((ref) {
  final helper = ref.watch(prefHelperProvider);
  return DioClient(
    prefHelper: helper,
    // Sessão revogada no servidor (senha/perfil alterados, usuário excluído): volta ao login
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
  final PrefHelper? _prefHelper;
  final void Function()? _onUnauthorized;
  bool _handlingUnauthorized = false;

  /// GETs que falham por rede/timeout/gateway são repetidos com espera crescente.
  /// Cobre o cold start do Render (o primeiro request pode levar 30-50 s).
  static const int _maxRetries = 2;
  static const String _retryKey = 'retry_attempt';

  DioClient({PrefHelper? prefHelper, void Function()? onUnauthorized})
      : _prefHelper = prefHelper,
        _onUnauthorized = onUnauthorized,
        _dio = Dio(
          BaseOptions(
            baseUrl: const String.fromEnvironment(
              'API_URL',
              defaultValue: 'https://barberosbao-api.onrender.com',
            ),
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 40),
            sendTimeout: const Duration(seconds: 20),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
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

          if (_shouldLogout(e)) {
            _triggerUnauthorized();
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
  bool _shouldLogout(DioException e) {
    if (e.response?.statusCode != 401) return false;
    final options = e.requestOptions;
    if (options.path.startsWith('/auth/') && options.path != '/auth/me') return false;
    return options.headers['Authorization'] != null;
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
