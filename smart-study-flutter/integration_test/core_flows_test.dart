import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/auth/presentation/login_screen.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/fake_flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_providers.dart';
import 'package:smart_study_flutter/features/flashcards/navigation/flashcards_routes.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcard_review_screen.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_models.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_repository.dart';
import 'package:smart_study_flutter/features/quiz/navigation/quiz_routes.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_play_screen.dart';
import 'package:smart_study_flutter/features/tutor/data/fake_tutor_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_chat_screen.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_chat_view_model.dart';

import '../test/helpers/fakes.dart';

class _IntegrationQuizRepo implements QuizRepository {
  _IntegrationQuizRepo(this.quiz);
  final QuizModel quiz;
  bool submitted = false;

  @override
  Future<Result<QuizModel>> generateQuiz(QuizGenerateRequest request) =>
      throw UnimplementedError();

  @override
  Future<Result<QuizModel>> getQuiz(String quizId) async =>
      Success<QuizModel>(quiz);

  @override
  Future<Result<List<QuizModel>>> listQuizzes({String? courseId}) async =>
      Success<List<QuizModel>>([quiz]);

  @override
  Future<Result<QuizSubmitResultModel>> submitQuiz({
    required String quizId,
    required List<QuizSubmitAnswer> answers,
  }) async {
    submitted = true;
    return const Success<QuizSubmitResultModel>(
      QuizSubmitResultModel(
        attemptId: 'att-e2e-1',
        quizId: 'quiz-e2e-1',
        score: 100,
        correctCount: 1,
        totalQuestions: 1,
        review: <QuestionReviewModel>[],
      ),
    );
  }

  @override
  Future<Result<void>> deleteQuiz(String quizId) async =>
      const Success<void>(null);

  @override
  Future<Result<void>> reindexDocument(String documentId) async =>
      const Success<void>(null);
}

class _EmptyCourseRepo implements CourseRepository {
  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async => const [];

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      const Success<List<CourseModel>>([]);

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) => throw UnimplementedError();
}

class _EmptyDocumentRepo implements DocumentRepository {
  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async => const [];

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async => const Success<List<DocumentModel>>([]);

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) async => Success<DocumentModel>(document);

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) => throw UnimplementedError();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('E2E 1: Login inline validation', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          googleSignInServiceProvider.overrideWithValue(
            FakeGoogleSignInService(),
          ),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        ],
        child: MaterialApp(
          theme: SmartStudyTheme.light,
          home: LoginScreen(
            onNavigateToRegister: () {},
            onLoginSuccess: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('Vui lòng nhập email.'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
  });

  testWidgets('E2E 2: Quiz option selection & submit', (tester) async {
    final quiz = QuizModel(
      id: 'quiz-e2e-1',
      courseId: 'c1',
      title: 'Quiz E2E',
      createdAt: DateTime.utc(2026, 12, 28),
      questions: const <QuizQuestionModel>[
        QuizQuestionModel(
          id: 'q1',
          prompt: 'Đa hình lúc chạy dùng cơ chế gì?',
          options: <String>[
            'Dynamic Method Dispatch',
            'Static Binding',
            'Overloading',
            'Macro',
          ],
          topic: 'Polymorphism',
        ),
      ],
    );
    final repo = _IntegrationQuizRepo(quiz);

    final router = GoRouter(
      initialLocation: QuizRoutes.playPath(quiz.id),
      routes: <RouteBase>[
        GoRoute(
          path: '${QuizRoutes.quiz}/${QuizRoutes.playSegment}',
          builder: (context, state) =>
              QuizPlayScreen(quizId: quiz.id, initialQuiz: quiz),
        ),
        GoRoute(
          path: '${QuizRoutes.quiz}/${QuizRoutes.resultSegment}',
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('Kết quả bài trắc nghiệm')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[quizRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(
          theme: SmartStudyTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('quiz_option_q1_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quiz_submit_button')));
    await tester.pumpAndSettle();

    expect(repo.submitted, isTrue);
    expect(find.text('Kết quả bài trắc nghiệm'), findsOneWidget);
  });

  testWidgets('E2E 3: Tutor Chat Citation BottomSheet', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    int? openedPage;

    final state = TutorChatUiState(
      sessionId: 'sess-e2e',
      courses: const [
        SelectableCourse(id: 'c1', name: 'Java OOP', documentCount: 1),
      ],
      selectedCourseId: 'c1',
      messages: [
        ChatMessageModel(
          id: 'm1',
          sessionId: 'sess-e2e',
          role: 'assistant',
          content: 'Câu trả lời kèm trích dẫn.',
          citations: [FakeTutorRepository.sampleCitations.first],
          createdAt: DateTime.utc(2026, 12, 28),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: SmartStudyTheme.light,
        home: Builder(
          builder: (context) => TutorChatView(
            uiState: state,
            inputController: controller,
            onSend: (_) {},
            onOpenDocumentPicker: () {},
            onTapCitation: (c) => showCitationBottomSheet(
              context,
              citation: c,
              onOpenPage: (_, page, __) => openedPage = page,
            ),
            onFeedback: (_, __) {},
            onRetryLastFailed: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CitationChip));
    await tester.pumpAndSettle();
    expect(find.byType(CitationBottomSheet), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('citation_open_page_button')));
    await tester.pumpAndSettle();
    expect(openedPage, 42);
  });

  testWidgets('E2E 4: Flashcard 3D flip unlocks 4 SM-2 rating buttons', (
    tester,
  ) async {
    final fakeRepo = FakeFlashcardRepository(
      clock: () => DateTime.utc(2026, 12, 28, 10),
    );
    final cards = await fakeRepo.getDueFlashcards();

    final container = ProviderContainer(
      overrides: <Override>[
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
        userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        googleSignInServiceProvider.overrideWithValue(
          FakeGoogleSignInService(),
        ),
        courseRepositoryProvider.overrideWithValue(_EmptyCourseRepo()),
        documentRepositoryProvider.overrideWithValue(_EmptyDocumentRepo()),
        flashcardRepositoryProvider.overrideWithValue(fakeRepo),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(
          makeTestUser(
            id: 'e2e-user',
            email: 'e2e@example.com',
            fullName: 'Sinh viên E2E',
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SmartStudyTheme.light,
          home: FlashcardReviewScreen(
            routeArgs: FlashcardReviewRouteArgs(
              cards: cards.take(2).toList(),
              courseId: 'course-java-oop-001',
              courseTitle: 'Java OOP',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Locked before flip
    expect(find.text('Thẻ 1/2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('flashcard_rate_easy')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ 1/2'), findsOneWidget);

    // Flip -> unlocked -> rate 'easy' -> moves to card 2
    await tester.tap(find.byKey(const ValueKey('flashcard_flip_tap_target')));
    await tester.pumpAndSettle();
    expect(find.text('Đáp án'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('flashcard_rate_easy')));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ 2/2'), findsOneWidget);
  });
}
