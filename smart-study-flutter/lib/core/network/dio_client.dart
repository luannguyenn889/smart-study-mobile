import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'api_config.dart';
import 'auth_interceptor.dart';

/// Factory creating configured [Dio] instances for Smart Study.
abstract final class DioClient {
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);
  static const Duration aiReceiveTimeout = Duration(seconds: 90);

  static BaseOptions baseOptions({String? baseUrl}) {
    return BaseOptions(
      baseUrl: baseUrl ?? ApiConfig.baseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      sendTimeout: sendTimeout,
      headers: const <String, dynamic>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );
  }

  /// Creates the primary API client with [AuthInterceptor] attached.
  ///
  /// Uses a dedicated interceptor-free [Dio] for refresh calls and retries so
  /// refresh failures cannot recurse and retried requests never re-enter
  /// [AuthInterceptor].
  static Dio createAuthenticatedDio({
    required TokenStorage tokenStorage,
    required int Function() getSessionGeneration,
    required Future<void> Function() onSessionExpired,
    String? baseUrl,
    HttpClientAdapter? httpClientAdapter,
  }) {
    final options = baseOptions(baseUrl: baseUrl);
    final mainDio = Dio(options);
    final refreshDio = Dio(options);
    final retryDio = Dio(options);

    if (httpClientAdapter != null) {
      mainDio.httpClientAdapter = httpClientAdapter;
      refreshDio.httpClientAdapter = httpClientAdapter;
      retryDio.httpClientAdapter = httpClientAdapter;
    }

    mainDio.interceptors.add(
      AuthInterceptor(
        tokenStorage: tokenStorage,
        refreshDio: refreshDio,
        retryDio: retryDio,
        getSessionGeneration: getSessionGeneration,
        onSessionExpired: onSessionExpired,
      ),
    );

    return mainDio;
  }
}
