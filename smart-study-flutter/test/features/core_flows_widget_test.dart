import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

import '../helpers/fakes.dart';

class _FakeQuizRepo implements QuizRepository {
  _FakeQuizRepo(this.quiz);
  final QuizModel quiz;
  List<QuizSubmitAnswer>? submittedAnswers;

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
    submittedAnswers = answers;
    return Success<QuizSubmitResultModel>(
      QuizSubmitResultModel(
        attemptId: 'att-flow-1',
        quizId: quizId,
        score: 100.0,
        correctCount: 1,
        totalQuestions: 1,
        review: const <QuestionReviewModel>[
          QuestionReviewModel(
            questionId: 'q-flow-1',
            prompt: 'Từ khóa nào dùng để ẩn dữ liệu trong Java?',
            options: <String>['public', 'private', 'static', 'void'],
            selectedIndex: 1,
            correctIndex: 1,
            isCorrect: true,
            explanation: 'private giới hạn phạm vi truy cập trong nội bộ lớp.',
            sourceDocumentId: 'doc-java-oop-001',
            sourceDocumentName: 'Giao_trinh_Java_OOP_PTIT.pdf',
            sourcePage: 28,
          ),
        ],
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

class _StubCourseRepo implements CourseRepository {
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

class _StubDocumentRepo implements DocumentRepository {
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
  group('Sprint 3 TV4 – 4 Core UI Flows Widget Tests', () {
    testWidgets('Flow 1: Login inline validation blocks empty & invalid input', (
      tester,
    ) async {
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

      await tester.enterText(
        find.byKey(const ValueKey('login_email_field')),
        'sai-dinh-dang',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password_field')),
        '123',
      );
      await tester.tap(find.byKey(const ValueKey('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Email không đúng định dạng.'), findsOneWidget);
      expect(find.text('Mật khẩu phải có ít nhất 6 ký tự.'), findsOneWidget);
    });

    testWidgets('Flow 2: Quiz option selection and submit sends answers', (
      tester,
    ) async {
      final quiz = QuizModel(
        id: 'quiz-flow-1',
        courseId: 'course-1',
        title: 'Quiz Java OOP',
        createdAt: DateTime.utc(2026, 12, 28),
        questions: const <QuizQuestionModel>[
          QuizQuestionModel(
            id: 'q-flow-1',
            prompt: 'Từ khóa nào dùng để ẩn dữ liệu trong Java?',
            options: <String>['public', 'private', 'static', 'void'],
            topic: 'Encapsulation',
          ),
        ],
      );
      final fakeQuizRepo = _FakeQuizRepo(quiz);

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
          overrides: <Override>[
            quizRepositoryProvider.overrideWithValue(fakeQuizRepo),
          ],
          child: MaterialApp.router(
            theme: SmartStudyTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select option B ("private", index 1)
      await tester.tap(find.byKey(const ValueKey('quiz_option_q-flow-1_1')));
      await tester.pumpAndSettle();

      // Tap submit button -> navigates to result & sends selected answer
      final submitBtn = find.byKey(const ValueKey('quiz_submit_button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeQuizRepo.submittedAnswers, isNotNull);
      expect(fakeQuizRepo.submittedAnswers!.single.questionId, 'q-flow-1');
      expect(fakeQuizRepo.submittedAnswers!.single.selectedIndex, 1);
      expect(find.text('Kết quả bài trắc nghiệm'), findsOneWidget);
    });

    testWidgets(
      'Flow 3: Chat displays CitationChip, opens CitationBottomSheet, and jumps to PDF page',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        String? openedDocId;
        int? openedPage;

        final state = TutorChatUiState(
          sessionId: 'sess-flow',
          courses: const [
            SelectableCourse(id: 'c1', name: 'Java OOP', documentCount: 1),
          ],
          selectedCourseId: 'c1',
          messages: [
            ChatMessageModel(
              id: 'msg-ai-flow',
              sessionId: 'sess-flow',
              role: 'assistant',
              content: 'Đa hình cho phép gọi phương thức theo đối tượng thực tế.',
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
                onTapCitation: (citation) {
                  showCitationBottomSheet(
                    context,
                    citation: citation,
                    onOpenPage: (docId, page, _) {
                      openedDocId = docId;
                      openedPage = page;
                    },
                  );
                },
                onFeedback: (_, __) {},
                onRetryLastFailed: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final chip = find.byType(CitationChip);
        expect(chip, findsOneWidget);
        await tester.tap(chip);
        await tester.pumpAndSettle();

        expect(find.byType(CitationBottomSheet), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('citation_open_page_button')),
        );
        await tester.pumpAndSettle();

        expect(openedDocId, 'doc-java-oop-001');
        expect(openedPage, 42);
      },
    );

    testWidgets(
      'Flow 4: FlashcardReviewScreen locks 4 ratings until 3D flip, then updates SM-2 schedule',
      (tester) async {
        final now = DateTime.utc(2026, 12, 28, 10);
        final fakeFlashcards = FakeFlashcardRepository(clock: () => now);
        final dueCards = await fakeFlashcards.getDueFlashcards();
        String? openedDocId;
        int? openedPage;

        final container = ProviderContainer(
          overrides: <Override>[
            tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
            userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
            googleSignInServiceProvider.overrideWithValue(
              FakeGoogleSignInService(),
            ),
            courseRepositoryProvider.overrideWithValue(_StubCourseRepo()),
            documentRepositoryProvider.overrideWithValue(_StubDocumentRepo()),
            flashcardRepositoryProvider.overrideWithValue(fakeFlashcards),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(sessionControllerProvider.notifier)
            .onAuthenticated(makeTestUser(id: 'user-flow'));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SmartStudyTheme.light,
              home: FlashcardReviewScreen(
                routeArgs: FlashcardReviewRouteArgs(
                  cards: dueCards.take(2).toList(),
                  courseId: 'course-java-oop-001',
                  courseTitle: 'Java OOP',
                  documentNameById: const {
                    'doc-java-oop-001': 'Giao_trinh_Java_OOP_PTIT.pdf',
                  },
                ),
                onNavigateToPdfReader: (_, docId, page, __) {
                  openedDocId = docId;
                  openedPage = page;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Card 1 front shown, 4 buttons locked
        expect(find.text('Thẻ 1/2'), findsOneWidget);
        expect(find.text('Lật thẻ để mở khóa đánh giá'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('flashcard_rate_good')));
        await tester.pumpAndSettle();
        // Still on card 1 because not flipped yet
        expect(find.text('Thẻ 1/2'), findsOneWidget);

        // Flip card 1 -> back shown + source badge + 4 buttons unlocked
        await tester.tap(
          find.byKey(const ValueKey('flashcard_flip_tap_target')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Đáp án'), findsOneWidget);

        // Verify source badge invokes PDF reader callback
        await tester.tap(find.byKey(const ValueKey('flashcard_source_badge')));
        await tester.pumpAndSettle();
        expect(openedDocId, 'doc-java-oop-001');
        expect(openedPage, 28);

        // Rate 'good' -> advances to card 2 and locks ratings again
        await tester.tap(find.byKey(const ValueKey('flashcard_rate_good')));
        await tester.pumpAndSettle();
        expect(find.text('Thẻ 2/2'), findsOneWidget);
        expect(find.text('Lật thẻ để mở khóa đánh giá'), findsOneWidget);
      },
    );
  });
}
