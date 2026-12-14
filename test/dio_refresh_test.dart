import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:barber_osbao/packages/core/network/dio_client.dart';
import 'package:barber_osbao/packages/core/storage/pref_helper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servidor falso: aceita só o access token em [validToken] e troca
/// refresh tokens conforme [refreshBehavior].
class FakeApi implements HttpClientAdapter {
  String validToken = 'access-2';
  String refreshBehavior = 'ok'; // ok | reject | offline
  int refreshCalls = 0;
  final List<String> seenAuth = [];

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      switch (refreshBehavior) {
        case 'reject':
          return _json(401, {'error': 'Sessão expirada'});
        case 'offline':
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          );
        default:
          return _json(200, {'token': validToken, 'refreshToken': 'refresh-2'});
      }
    }
    if (options.path == '/auth/logout') return _json(204, {});

    final auth = options.headers['Authorization']?.toString() ?? '';
    seenAuth.add(auth);
    if (auth != 'Bearer $validToken') {
      return _json(401, {'error': 'Token expirado'});
    }
    return _json(200, [
      {'ok': true},
    ]);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late PrefHelper prefs;
  late FakeApi api;
  late int logouts;
  late DioClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'access-1',
      'refresh_token': 'refresh-1',
    });
    prefs = PrefHelper(await SharedPreferences.getInstance());
    api = FakeApi();
    logouts = 0;
    client = DioClient(
      prefHelper: prefs,
      onUnauthorized: () => logouts++,
      adapter: api,
    );
  });

  test('expired access token is refreshed once and the request is retried', () async {
    final res = await client.dio.get<dynamic>('/clients');

    expect(res.statusCode, 200);
    expect(api.refreshCalls, 1);
    expect(prefs.getToken(), 'access-2');
    expect(prefs.getRefreshToken(), 'refresh-2');
    expect(api.seenAuth, ['Bearer access-1', 'Bearer access-2']);
    expect(logouts, 0);
  });

  test('concurrent 401s share a single refresh call', () async {
    final results = await Future.wait([
      client.dio.get<dynamic>('/clients'),
      client.dio.get<dynamic>('/appointments'),
      client.dio.get<dynamic>('/services'),
    ]);

    expect(results.every((r) => r.statusCode == 200), isTrue);
    expect(api.refreshCalls, 1);
  });

  test('rejected refresh logs the user out', () async {
    api.refreshBehavior = 'reject';

    await expectLater(client.dio.get<dynamic>('/clients'), throwsA(isA<DioException>()));
    await Future<void>.delayed(Duration.zero);

    expect(logouts, 1);
  });

  test('server unreachable during refresh keeps the session', () async {
    api.refreshBehavior = 'offline';

    await expectLater(client.dio.get<dynamic>('/clients'), throwsA(isA<DioException>()));
    await Future<void>.delayed(Duration.zero);

    expect(logouts, 0);
    expect(prefs.getRefreshToken(), 'refresh-1');
  });

  test('a 401 on login is a wrong password, not an expired session', () async {
    api.validToken = 'never';

    await expectLater(
      client.dio.post<dynamic>('/auth/login', data: {'email': 'a', 'password': 'b'}),
      throwsA(isA<DioException>()),
    );
    expect(api.refreshCalls, 0);
    expect(logouts, 0);
  });
}
