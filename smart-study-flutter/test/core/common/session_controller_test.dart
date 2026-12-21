import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/session_state.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/core/storage/token_storage.dart';

import '../../helpers/fakes.dart';

void main() {
  group('SessionController', () {
    late FakeTokenStorage tokenStorage;
    late FakeUserDataCleaner cleaner;
    late ProviderContainer container;

    setUp(() {
      tokenStorage = FakeTokenStorage();
      cleaner = FakeUserDataCleaner();
      container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(tokenStorage),
          userDataCleanerProvider.overrideWithValue(cleaner),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('logout clears tokens, calls clearUserData(userId), and bumps generation',
        () async {
      final userA = makeTestUser(id: 'user-A', email: 'a@example.com');
      await tokenStorage.saveTokens(
        const TokenPair(accessToken: 'a-access', refreshToken: 'a-refresh'),
      );

      final controller = container.read(sessionControllerProvider.notifier);
      controller.onAuthenticated(userA);
      final genAfterLogin =
          container.read(sessionControllerProvider).sessionGeneration;

      await controller.logout();

      final state = container.read(sessionControllerProvider);
      expect(state.status, SessionStatus.unauthenticated);
      expect(state.user, isNull);
      expect(state.sessionGeneration, greaterThan(genAfterLogin));
      expect(await tokenStorage.readTokens(), isNull);
      expect(cleaner.clearedUserIds, <String>['user-A']);
    });

    test('late restoreSession response after logout is ignored', () async {
      final userA = makeTestUser(id: 'user-A', email: 'a@example.com');
      await tokenStorage.saveTokens(
        const TokenPair(accessToken: 'a-access', refreshToken: 'a-refresh'),
      );

      final completer = Completer<Result<SessionUser>>();
      final controller = container.read(sessionControllerProvider.notifier);

      final restoreFuture = controller.restoreSession(() => completer.future);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // User logs out before GET /auth/me responds.
      await controller.logout();

      completer.complete(Success<SessionUser>(userA));
      await restoreFuture;

      final state = container.read(sessionControllerProvider);
      expect(state.status, SessionStatus.unauthenticated);
      expect(state.user, isNull);
    });

    test('restoreSession keeps tokens on transient network failure', () async {
      const tokens = TokenPair(
        accessToken: 'valid-access',
        refreshToken: 'valid-refresh',
      );
      await tokenStorage.saveTokens(tokens);

      final controller = container.read(sessionControllerProvider.notifier);
      await controller.restoreSession(
        () async => const Failure<SessionUser>(
          NetworkError(message: 'Mất kết nối mạng.'),
        ),
      );

      final state = container.read(sessionControllerProvider);
      expect(state.status, SessionStatus.unauthenticated);
      expect(state.terminationMessage, 'Mất kết nối mạng.');
      expect(await tokenStorage.readTokens(), tokens);
    });

    test('switching account A -> B isolates session state cleanly', () async {
      final userA = makeTestUser(id: 'user-A', email: 'a@example.com');
      final userB = makeTestUser(id: 'user-B', email: 'b@example.com');
      final controller = container.read(sessionControllerProvider.notifier);

      controller.onAuthenticated(userA);
      final genA = container.read(sessionControllerProvider).sessionGeneration;

      await controller.logout();
      expect(cleaner.clearedUserIds, <String>['user-A']);

      controller.onAuthenticated(userB);
      final stateB = container.read(sessionControllerProvider);
      expect(stateB.status, SessionStatus.authenticated);
      expect(stateB.user?.id, 'user-B');
      expect(stateB.user?.email, 'b@example.com');
      expect(stateB.sessionGeneration, greaterThan(genA));
    });
  });
}
