import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:barber_osbao/packages/core/models/user.dart';
import 'package:barber_osbao/packages/core/network/dio_client.dart';
import 'package:barber_osbao/packages/core/storage/pref_helper.dart';
import 'package:barber_osbao/packages/core/auth/domain/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final PrefHelper _prefHelper;
  final DioClient _dioClient;

  AuthRepositoryImpl(this._prefHelper, this._dioClient);

  User _parseUserFromBackend(Map<String, dynamic> data, {String? theme}) {
    return User(
      id: data['id']?.toString() ?? '',
      name: (data['name']?.toString() ?? 'Usuário').trim(),
      email: data['email']?.toString() ?? '',
      phone: data['phone']?.toString() ?? '',
      // Sem foto: string vazia e o avatar mostra as iniciais (antes baixava uma foto do Unsplash)
      avatarUrl: (data['avatarUrl'] != null && data['avatarUrl'].toString().isNotEmpty)
          ? data['avatarUrl'].toString()
          : '',
      theme: theme ?? _prefHelper.getTheme(),
      language: 'pt-BR',
      emailNotifications: true,
      pushNotifications: true,
      whatsappNotifications: false,
      role: (data['role']?.toString() ?? 'client').toLowerCase(),
    );
  }

  Future<User> _saveSession(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    final userData = data['user'] as Map<String, dynamic>;
    await _prefHelper.setToken(token);
    final refreshToken = data['refreshToken'];
    if (refreshToken is String && refreshToken.isNotEmpty) {
      await _prefHelper.setRefreshToken(refreshToken);
    }
    final user = _parseUserFromBackend(userData);
    await _prefHelper.setUserJson(jsonEncode(user.toJson()));
    await _prefHelper.setTheme(user.theme);
    return user;
  }

  @override
  Future<User?> getCurrentUser() async {
    final token = _prefHelper.getToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    final cachedJson = _prefHelper.getUserJson();
    if (cachedJson != null) {
      try {
        final localUser = User.fromJson(jsonDecode(cachedJson));
        return localUser;
      } catch (_) {}
    }

    // Tenta validar com a API /auth/me se não houver cache
    try {
      final response = await _dioClient.dio.get('/auth/me');
      if (response.statusCode == 200 && response.data != null) {
        final user = _parseUserFromBackend(response.data);
        await _prefHelper.setUserJson(jsonEncode(user.toJson()));
        return user;
      }
    } catch (_) {
      // Se o token estiver expirado ou inválido
      await _prefHelper.clearAuth();
    }
    return null;
  }

  @override
  Future<User> updateUser(User user) async {
    await _prefHelper.setUserJson(jsonEncode(user.toJson()));
    await _prefHelper.setTheme(user.theme);
    return user;
  }

  @override
  Future<void> logout() async {
    // Encerra a sessão também no servidor; sem rede, o token expira sozinho.
    final refreshToken = _prefHelper.getRefreshToken();
    await _prefHelper.clearAuth();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      unawaited(_dioClient.revokeSession(refreshToken));
    }
  }

  @override
  Future<User> login(String email, String password) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/login',
        data: {
          'email': email.trim().toLowerCase(),
          'password': password,
        },
      );

      return await _saveSession(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['error']?.toString() ?? 'Falha ao autenticar';
      throw Exception(errorMsg);
    }
  }

  @override
  Future<User> register({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? role,
  }) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/register',
        data: {
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'phone': phone?.trim(),
          'role': role ?? 'client',
        },
      );

      return await _saveSession(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['error']?.toString() ?? 'Falha ao criar conta';
      throw Exception(errorMsg);
    }
  }

  @override
  Future<User> loginWithGoogle({required String idToken}) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/google',
        data: {'idToken': idToken},
      );

      return await _saveSession(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['error']?.toString() ?? 'Falha ao conectar com Google';
      throw Exception(errorMsg);
    }
  }

  @override
  Future<String?> requestPhoneCode({required String phone}) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/phone/request',
        data: {'phone': phone.trim()},
      );
      return response.data?['devCode']?.toString();
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['error']?.toString() ?? 'Falha ao enviar o código';
      throw Exception(errorMsg);
    }
  }

  @override
  Future<User> loginWithPhone({
    required String phone,
    required String code,
    String? name,
  }) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/phone',
        data: {
          'phone': phone.trim(),
          'code': code.trim(),
          'name': name?.trim(),
        },
      );

      return await _saveSession(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final errorMsg = e.response?.data?['error']?.toString() ?? 'Falha ao autenticar por celular';
      throw Exception(errorMsg);
    }
  }

  @override
  Future<User> loginAsGuest({String? name}) async {
    try {
      final response = await _dioClient.dio.post(
        '/auth/guest',
        data: {
          'name': name?.trim() ?? 'Cliente Visitante',
        },
      );

      return await _saveSession(response.data as Map<String, dynamic>);
    } catch (_) {
      // Fallback offline se o backend estiver inacessível
      final guest = _parseUserFromBackend({
        'id': 'guest_${DateTime.now().millisecondsSinceEpoch}',
        'email': 'guest@barberosbao.com.br',
        'name': name?.trim().isNotEmpty == true ? name!.trim() : 'Cliente Visitante',
        'role': 'client',
      });
      await _prefHelper.setUserJson(jsonEncode(guest.toJson()));
      return guest;
    }
  }
}
