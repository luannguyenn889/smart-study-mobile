import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/session_state.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/auth/data/auth_models.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/auth/presentation/auth_event.dart';
import 'package:smart_study_flutter/features/auth/presentation/login_view_model.dart';
import 'package:smart_study_flutter/features/auth/presentation/register_view_model.dart';

import '../../helpers/fakes.dart';

void main() {
  group('RegisterViewModel', () {
    late FakeAuthRepository authRepo;
    late ProviderContainer container;

    setUp(() {
      authRepo = FakeAuthRepository();
      container = ProviderContainer(
        overrides: <Override>[
          authRepositoryProvider.overrideWithValue(authRepo),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('shows inline validation errors without calling repository', () async {
      final vm = container.read(registerViewModelProvider.notifier);
      vm.setFullName('A');
      vm.setEmail('not-an-email');
      vm.setPassword('123');
      vm.setConfirmPassword('456');

      await vm.submit();

      final state = container.read(registerViewModelProvider);
      expect(state.fullNameError, isNotNull);
      expect(state.emailError, isNotNull);
      expect(state.passwordError, isNotNull);
      expect(state.confirmPasswordError, isNotNull);
      expect(authRepo.registerCalls, 0);
    });

    test('shows Vietnamese error on duplicate email (409)', () async {
      authRepo.registerResult = const Failure<AuthUser>(
        ConflictError(message: 'Email này đã được đăng ký.'),
      );

      final vm = container.read(registerViewModelProvider.notifier);
      vm.setFullName('Nguyễn Văn A');
      vm.setEmail('dup@example.com');
      vm.setPassword('123456');
      vm.setConfirmPassword('123456');

      await vm.submit();

      final state = container.read(registerViewModelProvider);
      expect(state.generalError, 'Email này đã được đăng ký.');
      expect(state.isSubmitting, isFalse);
      expect(authRepo.registerCalls, 1);
    });

    test('emits NavigateToLogin one-shot event on successful registration',
        () async {
      authRepo.registerResult = Success<AuthUser>(
        makeTestUser(email: 'new@example.com'),
      );

      final events = <AuthEvent>[];
      final vm = container.read(registerViewModelProvider.notifier);
      final sub = vm.events.listen(events.add);

      vm.setFullName('Nguyễn Văn A');
      vm.setEmail('new@example.com');
      vm.setPassword('123456');
      vm.setConfirmPassword('123456');

      await vm.submit();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(events.whereType<ShowAuthMessage>(), hasLength(1));
      final navEvent = events.whereType<NavigateToLogin>().single;
      expect(navEvent.prefilledEmail, 'new@example.com');
    });
  });

  group('LoginViewModel', () {
    late FakeAuthRepository authRepo;
    late FakeGoogleSignInService googleService;
    late ProviderContainer container;

    setUp(() {
      authRepo = FakeAuthRepository();
      googleService = FakeGoogleSignInService();
      container = ProviderContainer(
        overrides: <Override>[
          authRepositoryProvider.overrideWithValue(authRepo),
          googleSignInServiceProvider.overrideWithValue(googleService),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('shows inline error for invalid credentials (401)', () async {
      authRepo.loginResult = const Failure<AuthUser>(
        UnauthorizedError(message: 'Email hoặc mật khẩu không đúng.'),
      );

      final vm = container.read(loginViewModelProvider.notifier);
      vm.setEmail('user@example.com');
      vm.setPassword('wrongpass');

      await vm.submit();

      final state = container.read(loginViewModelProvider);
      expect(state.generalError, 'Email hoặc mật khẩu không đúng.');
      expect(state.isSubmitting, isFalse);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.unknown,
      );
    });

    test('updates SessionController and emits NavigateAfterLogin on success',
        () async {
      final user = makeTestUser(id: 'u-42', email: 'sv@example.com');
      authRepo.loginResult = Success<AuthUser>(user);

      final events = <AuthEvent>[];
      final vm = container.read(loginViewModelProvider.notifier);
      final StreamSubscription<AuthEvent> sub = vm.events.listen(events.add);

      vm.setEmail('sv@example.com');
      vm.setPassword('secret123');

      await vm.submit();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      final session = container.read(sessionControllerProvider);
      expect(session.status, SessionStatus.authenticated);
      expect(session.user, user);
      expect(events.whereType<NavigateAfterLogin>(), hasLength(1));
    });

    test('Google Sign-In cancellation stops silently without error', () async {
      googleService.signInResult = const GoogleSignInCancelled();

      final vm = container.read(loginViewModelProvider.notifier);
      await vm.submitGoogleSignIn();

      final state = container.read(loginViewModelProvider);
      expect(state.isGoogleSubmitting, isFalse);
      expect(state.generalError, isNull);
      expect(authRepo.googleLoginCalls, 0);
    });

    test('Google Sign-In success authenticates session and navigates', () async {
      final user = makeTestUser(id: 'g-1', email: 'google@example.com');
      googleService.signInResult = const GoogleSignInSuccess('id-token-abc');
      authRepo.googleLoginResult = Success<AuthUser>(user);

      final events = <AuthEvent>[];
      final vm = container.read(loginViewModelProvider.notifier);
      final sub = vm.events.listen(events.add);

      await vm.submitGoogleSignIn();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(googleService.signInCalls, 1);
      expect(authRepo.googleLoginCalls, 1);
      expect(container.read(sessionControllerProvider).user, user);
      expect(events.whereType<NavigateAfterLogin>(), hasLength(1));
    });

    test('Google Sign-In backend failure surfaces Vietnamese error', () async {
      googleService.signInResult = const GoogleSignInSuccess('id-token-bad');
      authRepo.googleLoginResult = const Failure<AuthUser>(
        UnauthorizedError(
          message: 'Mã xác thực Google không hợp lệ hoặc đã hết hạn.',
        ),
      );

      final vm = container.read(loginViewModelProvider.notifier);
      await vm.submitGoogleSignIn();

      final state = container.read(loginViewModelProvider);
      expect(state.isGoogleSubmitting, isFalse);
      expect(
        state.generalError,
        'Mã xác thực Google không hợp lệ hoặc đã hết hạn.',
      );
      expect(container.read(sessionControllerProvider).isAuthenticated, isFalse);
    });
  });
}
