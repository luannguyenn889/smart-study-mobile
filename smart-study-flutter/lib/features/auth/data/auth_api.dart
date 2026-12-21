import 'package:dio/dio.dart';

import 'auth_models.dart';

/// Thin REST client wrapping the backend `/api/v1/auth/*` endpoints.
class AuthApi {
  const AuthApi(this._dio);

  final Dio _dio;

  Future<AuthUser> register(RegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: request.toJson(),
    );
    return AuthUser.fromJson(response.data!);
  }

  Future<TokenPair> login(LoginRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: request.toJson(),
    );
    return TokenPair.fromJson(response.data!);
  }

  Future<TokenPair> loginWithGoogle(String idToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/google',
      data: <String, dynamic>{'id_token': idToken},
    );
    return TokenPair.fromJson(response.data!);
  }

  Future<TokenPair> refresh(String refreshToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: <String, dynamic>{'refresh_token': refreshToken},
    );
    return TokenPair.fromJson(response.data!);
  }

  Future<AuthUser> getMe() async {
    final response = await _dio.get<Map<String, dynamic>>('/auth/me');
    return AuthUser.fromJson(response.data!);
  }
}
