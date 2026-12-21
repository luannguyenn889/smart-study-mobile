import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../core/storage/token_storage.dart';
import 'auth_api.dart';
import 'auth_models.dart';

/// Single source of truth for authentication operations.
abstract interface class AuthRepository {
  Future<Result<AuthUser>> register({
    required String fullName,
    required String email,
    required String password,
  });

  Future<Result<AuthUser>> login({
    required String email,
    required String password,
  });

  Future<Result<AuthUser>> loginWithGoogle({
    required String idToken,
  });

  Future<Result<AuthUser>> getCurrentUser();
}

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl({
    required AuthApi api,
    required TokenStorage tokenStorage,
  })  : _api = api,
        _tokenStorage = tokenStorage;

  final AuthApi _api;
  final TokenStorage _tokenStorage;

  @override
  Future<Result<AuthUser>> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final user = await _api.register(
        RegisterRequest(
          fullName: fullName,
          email: email,
          password: password,
        ),
      );
      return Success<AuthUser>(user);
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        return const Failure<AuthUser>(
          ConflictError(message: 'Email này đã được đăng ký.'),
        );
      }
      return Failure<AuthUser>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<AuthUser>(
        UnknownError(message: 'Không thể đăng ký tài khoản. Vui lòng thử lại.'),
      );
    }
  }

  @override
  Future<Result<AuthUser>> login({
    required String email,
    required String password,
  }) async {
    try {
      final tokens = await _api.login(
        LoginRequest(email: email, password: password),
      );
      await _tokenStorage.saveTokens(tokens);

      // Identify account immediately via GET /auth/me per Sprint 1 FR-S1.2.
      final userResult = await getCurrentUser();
      if (userResult is Failure<AuthUser>) {
        await _tokenStorage.clearTokens();
        return userResult;
      }
      return userResult;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        return const Failure<AuthUser>(
          UnauthorizedError(message: 'Email hoặc mật khẩu không đúng.'),
        );
      }
      return Failure<AuthUser>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<AuthUser>(
        UnknownError(message: 'Không thể đăng nhập. Vui lòng thử lại.'),
      );
    }
  }

  @override
  Future<Result<AuthUser>> loginWithGoogle({
    required String idToken,
  }) async {
    try {
      final tokens = await _api.loginWithGoogle(idToken);
      await _tokenStorage.saveTokens(tokens);

      final userResult = await getCurrentUser();
      if (userResult is Failure<AuthUser>) {
        await _tokenStorage.clearTokens();
        return userResult;
      }
      return userResult;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        return const Failure<AuthUser>(
          UnauthorizedError(
            message: 'Mã xác thực Google không hợp lệ hoặc đã hết hạn.',
          ),
        );
      }
      if (e.response?.statusCode == 503) {
        return const Failure<AuthUser>(
          ServiceUnavailableError(
            message: 'Máy chủ chưa cấu hình hoặc tạm thời không xác thực được Google.',
          ),
        );
      }
      return Failure<AuthUser>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<AuthUser>(
        UnknownError(
          message: 'Không thể đăng nhập bằng Google. Vui lòng thử lại.',
        ),
      );
    }
  }

  @override
  Future<Result<AuthUser>> getCurrentUser() async {
    try {
      final user = await _api.getMe();
      return Success<AuthUser>(user);
    } on DioException catch (e) {
      return Failure<AuthUser>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<AuthUser>(
        UnknownError(message: 'Không thể tải thông tin tài khoản.'),
      );
    }
  }
}

final authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(dioProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepositoryImpl(
    api: ref.watch(authApiProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  ),
);
