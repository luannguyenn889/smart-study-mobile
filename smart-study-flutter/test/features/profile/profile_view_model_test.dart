import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/session_state.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/core/storage/theme_mode_controller.dart';
import 'package:smart_study_flutter/features/auth/data/auth_models.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/profile/data/profile_models.dart';
import 'package:smart_study_flutter/features/profile/data/profile_repository.dart';
import 'package:smart_study_flutter/features/profile/presentation/profile_view_model.dart';

import '../../helpers/fakes.dart';

class _FakeProfileRepository implements ProfileRepository {
  _FakeProfileRepository(this._prefs);

  final FakePreferencesStorage _prefs;

  Result<AuthUser> userResult = Success<AuthUser>(makeTestUser());
  Result<ProfileStats> statsResult = const Success<ProfileStats>(
    ProfileStats(
      totalCourses: 3,
      totalDocumentsReady: 6,
      totalQuizzesTaken: 4,
      averageQuizScore: 85.0,
      dueFlashcardsCount: 10,
      totalStudyMinutes: 90,
      streakDays: 5,
    ),
  );

  @override
  Future<Result<AuthUser>> getCurrentUser() async => userResult;

  @override
  Future<Result<ProfileStats>> getStats() async => statsResult;

  @override
  Future<ProfileSettings> loadSettings() async {
    return ProfileSettings(
      themeMode: parseThemeMode(await _prefs.getThemeMode()),
      dailyGoalMinutes: await _prefs.getDailyGoalMinutes(),
      reminderEnabled: await _prefs.getReminderEnabled(),
      reminderTime: await _prefs.getReminderTime(),
      languageCode: await _prefs.getLanguageCode(),
    );
  }

  @override
  Future<void> saveDailyGoalMinutes(int minutes) =>
      _prefs.setDailyGoalMinutes(minutes);

  @override
  Future<void> saveLanguageCode(String code) => _prefs.setLanguageCode(code);

  @override
  Future<void> saveReminderEnabled(bool enabled) =>
      _prefs.setReminderEnabled(enabled);

  @override
  Future<void> saveReminderTime(String hhmm) => _prefs.setReminderTime(hhmm);
}

void main() {
  group('ProfileStats formatting', () {
    test('returns "Chưa có dữ liệu" when study minutes or streak are missing',
        () {
      const empty = ProfileStats(totalDocumentsReady: 2);
      expect(empty.formattedStudyHours, 'Chưa có dữ liệu');
      expect(empty.formattedDocuments, '2 PDF');
      expect(empty.formattedStreak, 'Chưa có dữ liệu');
    });

    test('converts verified minutes to hours and parses weekly_activity', () {
      final stats = ProfileStats.fromProgressJson(const <String, dynamic>{
        'total_courses': 2,
        'total_documents_ready': 4,
        'total_quizzes_taken': 3,
        'average_quiz_score': 78.5,
        'due_flashcards_count': 5,
        'streak_days': 4,
        'weekly_activity': <Map<String, dynamic>>[
          <String, dynamic>{'day': 'T2', 'study_minutes': 45},
          <String, dynamic>{'day': 'T3', 'study_minutes': 45},
        ],
      });

      expect(stats.totalStudyMinutes, 90);
      expect(stats.formattedStudyHours, '1.5 giờ');
      expect(stats.formattedStreak, '4 ngày');
    });
  });

  group('ProfileViewModel & ThemeModeController', () {
    test('loads user, stats, and saved settings on refresh', () async {
      final prefs = FakePreferencesStorage()
        ..themeMode = 'dark'
        ..dailyGoalMinutes = 45
        ..reminderEnabled = true
        ..reminderTime = '19:00'
        ..languageCode = 'en';
      final profileRepo = _FakeProfileRepository(prefs);

      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider.overrideWithValue(prefs),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(themeModeProvider.notifier).loadSavedThemeMode();
      final sub = container.listen(profileViewModelProvider, (_, __) {});
      addTearDown(sub.close);

      await container.read(profileViewModelProvider.notifier).ensureLoaded();

      final state = container.read(profileViewModelProvider);
      expect(state.user?.email, 'sv@example.com');
      expect(state.stats?.totalDocumentsReady, 6);
      expect(state.stats?.formattedStudyHours, '1.5 giờ');
      expect(state.stats?.formattedStreak, '5 ngày');
      expect(state.settings.themeMode, ThemeMode.dark);
      expect(state.settings.dailyGoalMinutes, 45);
      expect(state.settings.reminderEnabled, isTrue);
      expect(state.settings.reminderTime, '19:00');
      expect(state.settings.languageCode, 'en');
    });

    test('switches ThemeMode realtime and persists across app restarts',
        () async {
      final prefs = FakePreferencesStorage();
      final profileRepo = _FakeProfileRepository(prefs);

      final container1 = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider.overrideWithValue(prefs),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
      addTearDown(container1.dispose);
      final sub = container1.listen(profileViewModelProvider, (_, __) {});
      addTearDown(sub.close);

      await container1
          .read(profileViewModelProvider.notifier)
          .setThemeMode(ThemeMode.dark);

      expect(container1.read(themeModeProvider), ThemeMode.dark);
      expect(prefs.themeMode, 'dark');

      // Simulate app restart with a brand new ProviderContainer reading same prefs.
      final container2 = ProviderContainer(
        overrides: <Override>[
          preferencesStorageProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container2.dispose);
      await container2.read(themeModeProvider.notifier).loadSavedThemeMode();
      expect(container2.read(themeModeProvider), ThemeMode.dark);
    });

    test('saves study goal, reminder, and language preferences', () async {
      final prefs = FakePreferencesStorage();
      final profileRepo = _FakeProfileRepository(prefs);

      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider.overrideWithValue(prefs),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(profileViewModelProvider, (_, __) {});
      addTearDown(sub.close);

      final vm = container.read(profileViewModelProvider.notifier);
      await vm.setDailyGoalMinutes(60);
      await vm.setReminderEnabled(true);
      await vm.setReminderTime('21:30');
      await vm.setLanguageCode('en');

      expect(prefs.dailyGoalMinutes, 60);
      expect(prefs.reminderEnabled, isTrue);
      expect(prefs.reminderTime, '21:30');
      expect(prefs.languageCode, 'en');
    });

    test('logout signs out Google, clears tokens, and wipes user & PDF cache',
        () async {
      final prefs = FakePreferencesStorage();
      final tokens = FakeTokenStorage(
        const TokenPair(accessToken: 'acc', refreshToken: 'ref'),
      );
      final cleaner = FakeUserDataCleaner();
      final google = FakeGoogleSignInService();
      final profileRepo = _FakeProfileRepository(prefs);

      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(tokens),
          preferencesStorageProvider.overrideWithValue(prefs),
          userDataCleanerProvider.overrideWithValue(cleaner),
          googleSignInServiceProvider.overrideWithValue(google),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(sessionControllerProvider.notifier)
          .onAuthenticated(makeTestUser(id: 'user-99'));

      final sub = container.listen(profileViewModelProvider, (_, __) {});
      addTearDown(sub.close);

      await container.read(profileViewModelProvider.notifier).logout();

      expect(google.signOutCalls, 1);
      expect(tokens.clearCalls, 1);
      expect(cleaner.clearedUserIds, <String>['user-99']);
      expect(cleaner.clearAllPdfCachesCalls, greaterThanOrEqualTo(1));
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.unauthenticated,
      );
    });

    test('keeps cached session user when offline /auth/me fails', () async {
      final prefs = FakePreferencesStorage();
      final profileRepo = _FakeProfileRepository(prefs)
        ..userResult = const Failure<AuthUser>(
          NetworkError(message: 'Không có kết nối mạng.'),
        )
        ..statsResult = const Failure<ProfileStats>(
          NetworkError(message: 'Không có kết nối mạng.'),
        );

      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider.overrideWithValue(prefs),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          profileRepositoryProvider.overrideWithValue(profileRepo),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(sessionControllerProvider.notifier)
          .onAuthenticated(makeTestUser(fullName: 'Sinh viên Offline'));

      final sub = container.listen(profileViewModelProvider, (_, __) {});
      addTearDown(sub.close);

      await container.read(profileViewModelProvider.notifier).refresh();

      final state = container.read(profileViewModelProvider);
      expect(state.user?.fullName, 'Sinh viên Offline');
      expect(state.errorMessage, isNull);
    });
  });
}
