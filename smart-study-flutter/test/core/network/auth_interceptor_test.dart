import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/network/dio_client.dart';
import 'package:smart_study_flutter/core/storage/token_storage.dart';

import '../../helpers/fakes.dart';

void main() {
  group('AuthInterceptor', () {
    test('attaches Bearer token to protected paths and skips auth paths',
        () async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
        ),
      );
      final authHeaders = <String, String?>{};

      final adapter = FakeHttpClientAdapter((options) async {
        authHeaders[options.path] =
            options.headers['Authorization'] as String?;
        return jsonResponse(<String, dynamic>{'ok': true});
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => 1,
        onSessionExpired: () async {},
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      await dio.get<dynamic>('/courses');
      await dio.post<dynamic>('/auth/login');
      await dio.post<dynamic>('/auth/register');
      await dio.post<dynamic>('/auth/google');
      await dio.post<dynamic>('/auth/refresh');

      expect(authHeaders['/courses'], 'Bearer access-1');
      expect(authHeaders['/auth/login'], isNull);
      expect(authHeaders['/auth/register'], isNull);
      expect(authHeaders['/auth/google'], isNull);
      expect(authHeaders['/auth/refresh'], isNull);
    });

    test('single-flight refresh runs once for 3 concurrent 401 responses',
        () async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(
          accessToken: 'expired-access',
          refreshToken: 'valid-refresh',
        ),
      );
      var refreshCalls = 0;
      var sessionExpiredCalls = 0;
      final refreshCompleter = Completer<void>();

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          refreshCalls++;
          await refreshCompleter.future;
          return jsonResponse(<String, dynamic>{
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'token_type': 'bearer',
          });
        }

        final header = options.headers['Authorization'] as String?;
        if (header == 'Bearer expired-access') {
          return jsonResponse(
            <String, dynamic>{'detail': 'Token expired'},
            statusCode: 401,
          );
        }

        return jsonResponse(<String, dynamic>{'path': options.path});
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => 1,
        onSessionExpired: () async {
          sessionExpiredCalls++;
        },
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      final futures = <Future<Response<dynamic>>>[
        dio.get<dynamic>('/courses'),
        dio.get<dynamic>('/documents'),
        dio.get<dynamic>('/auth/me'),
      ];

      // Allow all 3 requests to hit 401 and coalesce onto the single refresh.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      refreshCompleter.complete();

      final responses = await Future.wait(futures);

      expect(refreshCalls, 1);
      expect(sessionExpiredCalls, 0);
      expect(await tokenStorage.readAccessToken(), 'new-access');
      expect(await tokenStorage.readRefreshToken(), 'new-refresh');
      expect(responses.map((r) => r.statusCode), everyElement(200));
    });

    test('retries each failing request at most once when 401 persists',
        () async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(
          accessToken: 'old-access',
          refreshToken: 'valid-refresh',
        ),
      );
      var protectedCalls = 0;
      var refreshCalls = 0;

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          refreshCalls++;
          return jsonResponse(<String, dynamic>{
            'access_token': 'still-bad-access',
            'refresh_token': 'new-refresh',
            'token_type': 'bearer',
          });
        }
        protectedCalls++;
        return jsonResponse(
          <String, dynamic>{'detail': 'Unauthorized'},
          statusCode: 401,
        );
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => 1,
        onSessionExpired: () async {},
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => dio.get<dynamic>('/courses'),
        throwsA(isA<DioException>()),
      );

      expect(refreshCalls, 1);
      expect(protectedCalls, 2); // initial attempt + 1 retry
    });

    test('calls onSessionExpired when refresh token is rejected (401)',
        () async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(
          accessToken: 'expired-access',
          refreshToken: 'revoked-refresh',
        ),
      );
      var sessionExpiredCalls = 0;

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          return jsonResponse(
            <String, dynamic>{'detail': 'Invalid refresh token'},
            statusCode: 401,
          );
        }
        return jsonResponse(
          <String, dynamic>{'detail': 'Expired'},
          statusCode: 401,
        );
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => 2,
        onSessionExpired: () async {
          sessionExpiredCalls++;
          await tokenStorage.clearTokens();
        },
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => dio.get<dynamic>('/courses'),
        throwsA(isA<DioException>()),
      );

      expect(sessionExpiredCalls, 1);
      expect(await tokenStorage.readTokens(), isNull);
    });

    test('does NOT terminate session on refresh network failure', () async {
      const initialTokens = TokenPair(
        accessToken: 'expired-access',
        refreshToken: 'valid-refresh',
      );
      final tokenStorage = FakeTokenStorage(initialTokens);
      var sessionExpiredCalls = 0;

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'No internet connection',
          );
        }
        return jsonResponse(
          <String, dynamic>{'detail': 'Expired'},
          statusCode: 401,
        );
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => 1,
        onSessionExpired: () async {
          sessionExpiredCalls++;
        },
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => dio.get<dynamic>('/courses'),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );

      expect(sessionExpiredCalls, 0);
      expect(await tokenStorage.readTokens(), initialTokens);
    });

    test('drops refreshed tokens when session generation changes mid-refresh',
        () async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(
          accessToken: 'old-access',
          refreshToken: 'old-refresh',
        ),
      );
      var sessionGeneration = 1;
      var sessionExpiredCalls = 0;
      final refreshCompleter = Completer<void>();

      final adapter = FakeHttpClientAdapter((options) async {
        if (options.path == '/auth/refresh') {
          await refreshCompleter.future;
          return jsonResponse(<String, dynamic>{
            'access_token': 'stale-new-access',
            'refresh_token': 'stale-new-refresh',
            'token_type': 'bearer',
          });
        }
        return jsonResponse(
          <String, dynamic>{'detail': 'Expired'},
          statusCode: 401,
        );
      });

      final dio = DioClient.createAuthenticatedDio(
        tokenStorage: tokenStorage,
        getSessionGeneration: () => sessionGeneration,
        onSessionExpired: () async {
          sessionExpiredCalls++;
        },
        baseUrl: 'http://test.local/api/v1',
        httpClientAdapter: adapter,
      );

      final requestFuture = dio.get<dynamic>('/courses');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Simulate user logging out while refresh is in flight.
      sessionGeneration = 2;
      await tokenStorage.clearTokens();
      refreshCompleter.complete();

      await expectLater(requestFuture, throwsA(isA<DioException>()));

      expect(sessionExpiredCalls, 0);
      expect(await tokenStorage.readTokens(), isNull);
    });
  });
}
