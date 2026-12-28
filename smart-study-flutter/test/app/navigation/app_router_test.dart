import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_study_flutter/app/navigation/app_router.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/auth/data/auth_models.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/courses/navigation/library_routes.dart';
import 'package:smart_study_flutter/features/dashboard/data/dashboard_repository.dart';
import 'package:smart_study_flutter/features/dashboard/navigation/dashboard_routes.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/profile/data/profile_models.dart';
import 'package:smart_study_flutter/features/profile/data/profile_repository.dart';
import 'package:smart_study_flutter/features/progress/data/progress_models.dart';
import 'package:smart_study_flutter/features/progress/data/progress_repository.dart';
import 'package:smart_study_flutter/features/progress/navigation/progress_routes.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_models.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_repository.dart';
import 'package:smart_study_flutter/features/tutor/navigation/tutor_routes.dart';
import 'package:smart_study_flutter/main.dart';

import '../../helpers/fakes.dart';

class _StubCourseRepository implements CourseRepository {
  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async =>
      const <CourseModel>[];

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      const Success<List<CourseModel>>(<CourseModel>[]);

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) =>
      throw UnimplementedError();
}

class _StubDocumentRepository implements DocumentRepository {
  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async =>
      const <DocumentModel>[];

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async =>
      const Success<List<DocumentModel>>(<DocumentModel>[]);

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) async =>
      Success<DocumentModel>(document);

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) =>
      throw UnimplementedError();
}

class _StubQuizRepository implements QuizRepository {
  @override
  Future<Result<QuizModel>> generateQuiz(QuizGenerateRequest request) =>
      throw UnimplementedError();

  @override
  Future<Result<QuizModel>> getQuiz(String quizId) =>
      throw UnimplementedError();

  @override
  Future<Result<List<QuizModel>>> listQuizzes({String? courseId}) async =>
      const Success<List<QuizModel>>(<QuizModel>[]);

  @override
  Future<Result<QuizSubmitResultModel>> submitQuiz({
    required String quizId,
    required List<QuizSubmitAnswer> answers,
  }) =>
      throw UnimplementedError();

  @override
  Future<Result<void>> deleteQuiz(String quizId) async =>
      const Success<void>(null);

  @override
  Future<Result<void>> reindexDocument(String documentId) async =>
      const Success<void>(null);
}

class _EmptyDashboardRepository implements DashboardRepository {
  @override
  Future<DashboardData> readCached(String userId) async =>
      const DashboardData();

  @override
  Future<Result<DashboardData>> refresh(String userId) async =>
      const Success<DashboardData>(DashboardData());
}

class _StubProgressRepository implements ProgressRepository {
  @override
  Future<ProgressSummaryModel?> readCached(String userId) async => null;

  @override
  Future<Result<ProgressSummaryModel>> refresh(String userId) async =>
      const Success<ProgressSummaryModel>(ProgressSummaryModel());
}

class _StubProfileRepository implements ProfileRepository {
  @override
  Future<Result<AuthUser>> getCurrentUser() async => Success<AuthUser>(
        makeTestUser(
          id: 'user-tv2',
          email: 'tv2@example.com',
          fullName: 'Thành viên 2',
        ),
      );

  @override
  Future<Result<ProfileStats>> getStats() async =>
      const Success<ProfileStats>(ProfileStats());

  @override
  Future<ProfileSettings> loadSettings() async => const ProfileSettings();

  @override
  Future<void> saveDailyGoalMinutes(int minutes) async {}

  @override
  Future<void> saveLanguageCode(String code) async {}

  @override
  Future<void> saveReminderEnabled(bool enabled) async {}

  @override
  Future<void> saveReminderTime(String hhmm) async {}
}

void main() {
  testWidgets(
    'Unauthenticated user trying private routes is redirected to Login',
    (tester) async {
      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          preferencesStorageProvider
              .overrideWithValue(FakePreferencesStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          dashboardRepositoryProvider
              .overrideWithValue(_EmptyDashboardRepository()),
          profileRepositoryProvider.overrideWithValue(_StubProfileRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SmartStudyApp(),
        ),
      );
      await tester.pumpAndSettle();

      final router = container.read(appRouterProvider);

      for (final privatePath in <String>[
        DashboardRoutes.home,
        LibraryRoutes.library,
        ProgressRoutes.progress,
        TutorRoutes.root,
      ]) {
        router.go(privatePath);
        await tester.pumpAndSettle();
        expect(find.text('Chào mừng trở lại'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Authenticated user lands on Home, switches all 5 tabs, logs out, and cannot reopen private screens',
    (tester) async {
      final tokenStorage = FakeTokenStorage(
        const TokenPair(accessToken: 'access-1', refreshToken: 'refresh-1'),
      );
      final authRepo = FakeAuthRepository()
        ..getCurrentUserResult = Success<AuthUser>(
          makeTestUser(
            id: 'user-tv2',
            email: 'tv2@example.com',
            fullName: 'Thành viên 2',
          ),
        );
      final cleaner = FakeUserDataCleaner();

      final container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(tokenStorage),
          preferencesStorageProvider
              .overrideWithValue(FakePreferencesStorage()),
          userDataCleanerProvider.overrideWithValue(cleaner),
          authRepositoryProvider.overrideWithValue(authRepo),
          googleSignInServiceProvider
              .overrideWithValue(FakeGoogleSignInService()),
          courseRepositoryProvider.overrideWithValue(_StubCourseRepository()),
          documentRepositoryProvider
              .overrideWithValue(_StubDocumentRepository()),
          quizRepositoryProvider.overrideWithValue(_StubQuizRepository()),
          dashboardRepositoryProvider
              .overrideWithValue(_EmptyDashboardRepository()),
          progressRepositoryProvider
              .overrideWithValue(_StubProgressRepository()),
          profileRepositoryProvider.overrideWithValue(_StubProfileRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SmartStudyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Sprint 2: sau đăng nhập mở thẳng tab Home.
      expect(find.text('Xin chào, 2'), findsOneWidget);
      expect(find.text('Tiếp tục học'), findsOneWidget);

      // Kiểm tra đủ 5 nhãn trên NavigationBar.
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Thư viện'), findsOneWidget);
      expect(find.text('Luyện tập'), findsOneWidget);
      expect(find.text('Tiến độ'), findsOneWidget);
      expect(find.text('Cá nhân'), findsOneWidget);

      // Chuyển qua từng tab: Thư viện -> Luyện tập -> Tiến độ -> Cá nhân.
      await tester.tap(find.text('Thư viện'));
      await tester.pumpAndSettle();
      expect(find.text('Thư viện của tôi'), findsOneWidget);

      await tester.tap(find.text('Luyện tập'));
      await tester.pumpAndSettle();
      expect(find.text('Luyện tập trắc nghiệm'), findsOneWidget);

      await tester.tap(find.text('Tiến độ'));
      await tester.pumpAndSettle();
      expect(find.text('Tiến độ học tập'), findsOneWidget);

      await tester.tap(find.text('Cá nhân'));
      await tester.pumpAndSettle();
      expect(find.text('Thành viên 2'), findsOneWidget);

      // Đăng xuất qua SessionController.
      await container.read(sessionControllerProvider.notifier).logout();
      await tester.pumpAndSettle();

      // Đã quay về Login và xóa sạch lịch sử điều hướng (không Back được).
      expect(find.text('Chào mừng trở lại'), findsOneWidget);
      final loginContext = tester.element(find.text('Chào mừng trở lại'));
      expect(Navigator.of(loginContext).canPop(), isFalse);
      expect(GoRouter.of(loginContext).canPop(), isFalse);

      // Thử mở lại màn hình cần đăng nhập -> bị chặn về Login.
      container.read(appRouterProvider).go(DashboardRoutes.home);
      await tester.pumpAndSettle();
      expect(find.text('Chào mừng trở lại'), findsOneWidget);
    },
  );

  testWidgets('Data screen supports 4 required states: Loading/Empty/Error/Success',
      (tester) async {
    Future<void> pumpState(String mode) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SmartStudyTheme.light,
          home: Scaffold(
            appBar: const SmartStudyTopBar(title: 'Màn dữ liệu'),
            body: switch (mode) {
              'loading' => const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: LoadingSkeletonList(itemCount: 2),
                ),
              'empty' => const EmptyStateView(
                  title: 'Chưa có dữ liệu',
                  description: 'Danh sách hiện đang trống.',
                ),
              'error' => ErrorRetryView(
                  message: 'Mất kết nối mạng',
                  onRetry: () {},
                ),
              _ => const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: SmartStudyCard(child: Text('Nội dung thành công')),
                ),
            },
          ),
        ),
      );
      await tester.pump();
    }

    await pumpState('loading');
    expect(find.byType(LoadingSkeleton), findsNWidgets(2));

    await pumpState('empty');
    expect(find.text('Chưa có dữ liệu'), findsOneWidget);

    await pumpState('error');
    expect(find.text('Mất kết nối mạng'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);

    await pumpState('success');
    expect(find.text('Nội dung thành công'), findsOneWidget);
  });
}
