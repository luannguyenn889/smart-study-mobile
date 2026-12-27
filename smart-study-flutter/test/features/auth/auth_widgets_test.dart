import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/auth/presentation/login_screen.dart';
import 'package:smart_study_flutter/features/auth/presentation/onboarding_screen.dart';
import 'package:smart_study_flutter/features/auth/presentation/register_screen.dart';
import 'package:smart_study_flutter/features/profile/presentation/profile_screen.dart';

import '../../helpers/fakes.dart';

Widget _wrapForTest(
  Widget child, {
  required Brightness brightness,
  List<Override> overrides = const <Override>[],
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B63CE),
          brightness: brightness,
        ),
      ),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  void setPhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
    final modeLabel = brightness == Brightness.light ? 'Light' : 'Dark';

    testWidgets('OnboardingScreen renders cleanly ($modeLabel, 360dp, 1.3x)', (
      tester,
    ) async {
      setPhoneSize(tester);
      await tester.pumpWidget(
        _wrapForTest(
          OnboardingScreen(onGetStarted: () {}, onLogin: () {}),
          brightness: brightness,
          overrides: <Override>[
            preferencesStorageProvider.overrideWithValue(
              FakePreferencesStorage(),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Học thông minh hơn mỗi ngày'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);
      expect(find.text('Đăng nhập'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'LoginScreen renders and validates inline ($modeLabel, 360dp, 1.3x)',
      (tester) async {
        setPhoneSize(tester);
        await tester.pumpWidget(
          _wrapForTest(
            LoginScreen(onNavigateToRegister: () {}, onLoginSuccess: () {}),
            brightness: brightness,
            overrides: <Override>[
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              googleSignInServiceProvider.overrideWithValue(
                FakeGoogleSignInService(),
              ),
              tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
              userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('login_google_button')),
          findsOneWidget,
        );
        expect(find.text('Tiếp tục với Google'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('login_submit_button')));
        await tester.pumpAndSettle();

        expect(find.text('Vui lòng nhập email.'), findsOneWidget);
        expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RegisterScreen renders and validates inline ($modeLabel, 360dp, 1.3x)',
      (tester) async {
        setPhoneSize(tester);
        await tester.pumpWidget(
          _wrapForTest(
            RegisterScreen(onNavigateToLogin: (_) {}),
            brightness: brightness,
            overrides: <Override>[
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              googleSignInServiceProvider.overrideWithValue(
                FakeGoogleSignInService(),
              ),
              tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
              userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('register_google_button')),
          findsOneWidget,
        );

        final submitBtn = find.byKey(const ValueKey('register_submit_button'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Vui lòng nhập họ và tên.'), findsOneWidget);
        expect(find.text('Vui lòng nhập email.'), findsOneWidget);
        expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
        expect(find.text('Vui lòng xác nhận mật khẩu.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ProfileScreen shows logout confirmation and clears session ($modeLabel)',
      (tester) async {
        setPhoneSize(tester);
        final cleaner = FakeUserDataCleaner();
        final tokenStorage = FakeTokenStorage();
        final googleService = FakeGoogleSignInService();
        final container = ProviderContainer(
          overrides: <Override>[
            tokenStorageProvider.overrideWithValue(tokenStorage),
            userDataCleanerProvider.overrideWithValue(cleaner),
            googleSignInServiceProvider.overrideWithValue(googleService),
          ],
        );
        addTearDown(container.dispose);

        final user = makeTestUser(id: 'u-99', fullName: 'Trần Thị B');
        await container
            .read(sessionControllerProvider.notifier)
            .onAuthenticated(user);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF0B63CE),
                  brightness: brightness,
                ),
              ),
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: const ProfileScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Trần Thị B'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('profile_logout_button')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('logout_confirm_button')));
        await tester.pumpAndSettle();

        expect(
          container.read(sessionControllerProvider).isAuthenticated,
          isFalse,
        );
        expect(cleaner.clearedUserIds, <String>['u-99']);
        expect(googleService.signOutCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
