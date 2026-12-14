import 'package:barber_osbao/packages/core/models/user.dart';

abstract class AuthRepository {
  Future<User?> getCurrentUser();
  Future<User> updateUser(User user);
  Future<void> logout();
  Future<User> login(String email, String password);
  Future<User> register({
    required String name,
    required String email,
    required String password,
    String? phone,
    String? role,
  });
  /// [idToken] é o ID token emitido pelo Google; o servidor valida a assinatura
  /// e tira dele o e-mail (o app nunca informa o e-mail diretamente).
  Future<User> loginWithGoogle({required String idToken});

  /// Pede ao servidor que envie um código por WhatsApp.
  /// Retorna o código só em ambiente de desenvolvimento sem WhatsApp configurado.
  Future<String?> requestPhoneCode({required String phone});

  Future<User> loginWithPhone({
    required String phone,
    required String code,
    String? name,
  });
  Future<User> loginAsGuest({String? name});
}
