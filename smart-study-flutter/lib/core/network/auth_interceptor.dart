import 'dart:async';

import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

/// Outcome of a token refresh attempt.
sealed class RefreshOutcome {
  const RefreshOutcome();
}

final class RefreshSuccess extends RefreshOutcome {
  const RefreshSuccess(this.tokens);
  final TokenPair tokens;
}

final class RefreshRejected extends RefreshOutcome {
  const RefreshRejected();
}

final class RefreshNetworkFailure extends RefreshOutcome {
  const RefreshNetworkFailure(this.exception);
  final DioException exception;
}

final class RefreshStale extends RefreshOutcome {
  const RefreshStale();
}

/// Attaches Bearer tokens and performs single-flight refresh on 401 responses.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshDio,
    required Dio retryDio,
    required int Function() getSessionGeneration,
    required Future<void> Function() onSessionExpired,
  })  : _tokenStorage = tokenStorage,
        _refreshDio = refreshDio,
        _retryDio = retryDio,
        _getSessionGeneration = getSessionGeneration,
        _onSessionExpired = onSessionExpired;

  static const String _retriedKey = '_auth_retried';
  static const String _generationKey = '_session_generation';
  static const List<String> _excludedPaths = <String>[
    '/auth/login',
    '/auth/register',
    '/auth/google',
    '/auth/refresh',
  ];

  final TokenStorage _tokenStorage;
  final Dio _refreshDio;
  final Dio _retryDio;
  final int Function() _getSessionGeneration;
  final Future<void> Function() _onSessionExpired;

  Future<RefreshOutcome>? _ongoingRefresh;
  int? _ongoingRefreshGeneration;

  static bool isExcludedPath(String path) {
    final normalized = path.split('?').first.replaceAll(RegExp(r'/+$'), '');
    for (final excluded in _excludedPaths) {
      if (normalized == excluded || normalized.endsWith(excluded)) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.extra[_generationKey] = _getSessionGeneration();

    if (!isExcludedPath(options.path)) {
      final token = await _tokenStorage.readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final statusCode = err.response?.statusCode;
    final alreadyRetried = options.extra[_retriedKey] == true;

    if (statusCode != 401 ||
        isExcludedPath(options.path) ||
        alreadyRetried) {
      handler.next(err);
      return;
    }

    final currentGeneration = _getSessionGeneration();
    final requestGeneration = options.extra[_generationKey] as int?;

    if (requestGeneration != null && requestGeneration != currentGeneration) {
      handler.next(err);
      return;
    }

    final outcome = await _getOrStartRefresh(currentGeneration);

    switch (outcome) {
      case RefreshStale():
        handler.next(err);
        return;

      case RefreshRejected():
        if (_getSessionGeneration() == currentGeneration) {
          await _onSessionExpired();
        }
        handler.next(err);
        return;

      case RefreshNetworkFailure(:final exception):
        handler.next(exception);
        return;

      case RefreshSuccess(:final tokens):
        if (_getSessionGeneration() != currentGeneration) {
          handler.next(err);
          return;
        }

        final retryOptions = options.copyWith(
          headers: <String, dynamic>{
            ...options.headers,
            'Authorization': 'Bearer ${tokens.accessToken}',
          },
          extra: <String, dynamic>{
            ...options.extra,
            _retriedKey: true,
            _generationKey: currentGeneration,
          },
        );

        try {
          final response = await _retryDio.fetch<dynamic>(retryOptions);
          if (_getSessionGeneration() != currentGeneration) {
            handler.next(err);
            return;
          }
          handler.resolve(response);
        } on DioException catch (retryError) {
          handler.next(retryError);
        }
    }
  }

  Future<RefreshOutcome> _getOrStartRefresh(int generation) {
    final existing = _ongoingRefresh;
    if (existing != null && _ongoingRefreshGeneration == generation) {
      return existing;
    }

    final future = _performRefresh(generation);
    _ongoingRefresh = future;
    _ongoingRefreshGeneration = generation;

    future.whenComplete(() {
      if (identical(_ongoingRefresh, future)) {
        _ongoingRefresh = null;
        _ongoingRefreshGeneration = null;
      }
    });

    return future;
  }

  Future<RefreshOutcome> _performRefresh(int generation) async {
    final refreshToken = await _tokenStorage.readRefreshToken();
    if (_getSessionGeneration() != generation) {
      return const RefreshStale();
    }
    if (refreshToken == null || refreshToken.isEmpty) {
      return const RefreshRejected();
    }

    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: <String, dynamic>{'refresh_token': refreshToken},
      );

      if (_getSessionGeneration() != generation) {
        return const RefreshStale();
      }

      final data = response.data;
      if (data == null ||
          data['access_token'] is! String ||
          data['refresh_token'] is! String) {
        return const RefreshRejected();
      }

      final newTokens = TokenPair.fromJson(data);
      await _tokenStorage.saveTokens(newTokens);

      if (_getSessionGeneration() != generation) {
        await _tokenStorage.clearTokens();
        return const RefreshStale();
      }

      return RefreshSuccess(newTokens);
    } on DioException catch (e) {
      if (_getSessionGeneration() != generation) {
        return const RefreshStale();
      }
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        return const RefreshRejected();
      }
      return RefreshNetworkFailure(e);
    }
  }
}
