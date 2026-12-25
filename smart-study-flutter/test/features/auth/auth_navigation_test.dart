import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/auth/data/auth_models.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/dashboard/data/dashboard_repository.dart';
import 'package:smart_study_flutter/main.dart';

import '../../helpers/fakes.dart';

class _EmptyDashboardRepository implements DashboardRepository {
  @override
  Future<DashboardData> readCached(String userId) async =>
      const DashboardData();

  @override
  Future<Result<DashboardData>> refresh(String userId) async =>
      const Success<DashboardData>(DashboardData());
}

void main() {
  testWidgets(
    'Onboarding -> Login -> Library -> Profile -> Logout clears data and blocks Back',
    (tester) async {
      final tokenStorage = FakeTokenStorage();
      final prefsStorage = FakePreferencesStorage();
      final cleaner = FakeUserDataCleaner();
      final authRepo = FakeAuthRepository();
      final googleService = FakeGoogleSignInService();
      final user = makeTestUser(
        id: 'user-e2e-1',
        email: 'sv@example.com',
        fullName: 'Lê Minh Khoa',
      );
      authRepo.loginResult = Success<AuthUser>(user);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            tokenStorageProvider.overrideWithValue(tokenStorage),
            preferencesStorageProvider.overrideWithValue(prefsStorage),
            userDataCleanerProvider.overrideWithValue(cleaner),
            authRepositoryProvider.overrideWithValue(authRepo),
            googleSignInServiceProvider.overrideWithValue(googleService),
            dashboardRepositoryProvider
                .overrideWithValue(_EmptyDashboardRepository()),
          ],
          child: const SmartStudyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Học thông minh hơn mỗi ngày'), findsOneWidget);

      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();
      expect(find.text('Chào mừng trở lại'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('login_email_field')),
        'sv@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password_field')),
        'secret123',
      );
      await tester.tap(find.byKey(const ValueKey('login_submit_button')));
      await tester.pumpAndSettle();

      expect(authRepo.loginCalls, 1);
      expect(find.text('Xin chào, Khoa'), findsOneWidget);

      await tester.tap(find.text('Thư viện'));
      await tester.pumpAndSettle();
      expect(find.text('Thư viện của tôi'), findsOneWidget);

      await tester.tap(find.text('Cá nhân'));
      await tester.pumpAndSettle();

      expect(find.text('Lê Minh Khoa'), findsOneWidget);
      expect(find.text('sv@example.com'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('profile_logout_button')));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logout_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Chào mừng trở lại'), findsOneWidget);
      expect(cleaner.clearedUserIds, <String>['user-e2e-1']);
      expect(await tokenStorage.readTokens(), isNull);

      final loginContext = tester.element(find.text('Chào mừng trở lại'));
      expect(Navigator.of(loginContext).canPop(), isFalse);
      expect(GoRouter.of(loginContext).canPop(), isFalse);
    },
  );
}
