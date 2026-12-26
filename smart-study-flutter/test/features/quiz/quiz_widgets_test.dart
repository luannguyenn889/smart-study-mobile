import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_models.dart';
import 'package:smart_study_flutter/features/quiz/navigation/quiz_routes.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_hub_screen.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_play_screen.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_result_screen.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_ui_state.dart';

Widget _wrap(
  Widget child, {
  required Brightness brightness,
  List<Override> overrides = const <Override>[],
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: brightness == Brightness.light
          ? SmartStudyTheme.light
          : SmartStudyTheme.dark,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 20);
  final sampleCourse = CourseModel(
    id: 'course-1',
    userId: 'user-1',
    name: 'Lập trình Java OOP',
    createdAt: now,
    updatedAt: now,
  );
  final sampleDoc = DocumentModel(
    id: 'doc-1',
    userId: 'user-1',
    courseId: 'course-1',
    filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
    fileSizeBytes: 2048,
    pageCount: 120,
    chunkCount: 200,
    status: DocumentStatus.ready,
    createdAt: now,
    updatedAt: now,
  );
  final sampleQuiz = QuizModel(
    id: 'quiz-1',
    courseId: 'course-1',
    title: 'Quiz: Đa hình trong Java',
    topic: 'Polymorphism',
    createdAt: now,
    attemptCount: 2,
    latestScore: 80.0,
    bestScore: 90.0,
    questions: const <QuizQuestionModel>[
      QuizQuestionModel(
        id: 'q-1',
        prompt: 'Đa hình lúc biên dịch là gì?',
        options: <String>[
          'Method Overloading',
          'Method Overriding',
          'Dynamic Dispatch',
          'Garbage Collection',
        ],
        topic: 'Polymorphism',
      ),
    ],
  );
  final sampleArgs = QuizResultArgs(
    quiz: sampleQuiz,
    elapsedSeconds: 95,
    result: const QuizSubmitResultModel(
      attemptId: 'att-1',
      quizId: 'quiz-1',
      score: 80.0,
      correctCount: 4,
      totalQuestions: 5,
      review: <QuestionReviewModel>[
        QuestionReviewModel(
          questionId: 'q-3',
          prompt: 'Từ khóa nào ngăn không cho ghi đè phương thức?',
          options: <String>['public', 'final', 'protected', 'abstract'],
          selectedIndex: 3,
          correctIndex: 1,
          isCorrect: false,
          explanation: 'Từ khóa final ngăn lớp con ghi đè phương thức.',
          sourceDocumentId: 'doc-java-oop-001',
          sourceDocumentName: 'Giao_trinh_Java_OOP_PTIT.pdf',
          sourcePage: 42,
        ),
      ],
    ),
  );

  void setPhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
    final mode = brightness == Brightness.light ? 'Light' : 'Dark';

    testWidgets('QuizHubView handles 4 states and 503 retry banner ($mode)',
        (tester) async {
      setPhoneSize(tester);

      await tester.pumpWidget(
        _wrap(
          QuizHubView(
            uiState: const QuizConfigUiState(isLoadingData: true),
            onRefresh: () async {},
            onPickCourseAndDocs: () {},
            onNumQuestionsChanged: (_) {},
            onTopicChanged: (_) {},
            onGenerate: () {},
            onOpenQuiz: (_) {},
          ),
          brightness: brightness,
        ),
      );
      expect(find.byType(LoadingSkeleton), findsWidgets);

      await tester.pumpWidget(
        _wrap(
          QuizHubView(
            uiState: const QuizConfigUiState(),
            onRefresh: () async {},
            onPickCourseAndDocs: () {},
            onNumQuestionsChanged: (_) {},
            onTopicChanged: (_) {},
            onGenerate: () {},
            onOpenQuiz: (_) {},
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa có môn học nào'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          QuizHubView(
            uiState: const QuizConfigUiState(loadError: 'Mất kết nối mạng.'),
            onRefresh: () async {},
            onPickCourseAndDocs: () {},
            onNumQuestionsChanged: (_) {},
            onTopicChanged: (_) {},
            onGenerate: () {},
            onOpenQuiz: (_) {},
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mất kết nối mạng.'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          QuizHubView(
            uiState: QuizConfigUiState(
              courses: <CourseModel>[sampleCourse],
              documents: <DocumentModel>[sampleDoc],
              quizzes: <QuizModel>[sampleQuiz],
              selectedCourseId: sampleCourse.id,
              generateError: 'Hệ thống AI tạm thời chưa thể tạo câu hỏi.',
            ),
            onRefresh: () async {},
            onPickCourseAndDocs: () {},
            onNumQuestionsChanged: (_) {},
            onTopicChanged: (_) {},
            onGenerate: () {},
            onOpenQuiz: (_) {},
            onDeleteQuiz: (_) {},
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tạo bài trắc nghiệm mới'), findsOneWidget);
      final errorBanner = find.byKey(const ValueKey('quiz_generate_error_banner'));
      await tester.scrollUntilVisible(
        errorBanner,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(errorBanner, findsOneWidget);

      final historyCard = find.byKey(const ValueKey('quiz-1'));
      await tester.scrollUntilVisible(
        historyCard,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(historyCard, findsOneWidget);
      expect(find.text('80% • 2 lần làm'), findsOneWidget);

      final deleteBtn = find.byKey(const ValueKey('delete_quiz_quiz-1'));
      expect(deleteBtn, findsOneWidget);
      final deleteSize = tester.getSize(deleteBtn);
      expect(deleteSize.width, greaterThanOrEqualTo(48));
      expect(deleteSize.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'QuizHubView shows generating progress card and difficulty chips ($mode)',
        (tester) async {
      setPhoneSize(tester);

      await tester.pumpWidget(
        _wrap(
          QuizHubView(
            uiState: QuizConfigUiState(
              courses: <CourseModel>[sampleCourse],
              documents: <DocumentModel>[sampleDoc],
              quizzes: <QuizModel>[sampleQuiz],
              selectedCourseId: sampleCourse.id,
              numQuestions: 15,
              difficulty: QuizDifficulty.hard,
              isGenerating: true,
            ),
            onRefresh: () async {},
            onPickCourseAndDocs: () {},
            onNumQuestionsChanged: (_) {},
            onTopicChanged: (_) {},
            onDifficultyChanged: (_) {},
            onGenerate: () {},
            onOpenQuiz: (_) {},
            onDeleteQuiz: (_) {},
          ),
          brightness: brightness,
        ),
      );
      await tester.pump();

      final progressCard =
          find.byKey(const ValueKey('quiz_generating_progress_card'));
      await tester.scrollUntilVisible(
        progressCard,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(progressCard, findsOneWidget);
      expect(
        find.text('Đang trích xuất kiến thức & biên soạn 15 câu hỏi...'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('QuizPlayView renders cleanly and handles option tap ($mode)',
        (tester) async {
      setPhoneSize(tester);
      int? tappedOption;

      await tester.pumpWidget(
        _wrap(
          QuizPlayView(
            uiState: QuizPlayUiState(
              quiz: sampleQuiz,
              elapsedSeconds: 12,
              selectedAnswers: const <String, int>{'q-1': 0},
            ),
            onRetryLoad: () {},
            onSelectOption: (index) => tappedOption = index,
            onPrevious: () {},
            onNext: () {},
            onSubmit: () {},
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Câu 1 / 1'), findsOneWidget);
      expect(find.text('00:12'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('quiz_option_q-1_2')));
      await tester.pump();

      expect(tappedOption, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'QuizResultScreen opens CitationBottomSheet and invokes PDF callback ($mode)',
        (tester) async {
      setPhoneSize(tester);
      String? openedDocId;
      int? openedPage;

      await tester.pumpWidget(
        _wrap(
          QuizResultScreen(args: sampleArgs),
          brightness: brightness,
          overrides: <Override>[
            quizOpenPdfPageProvider.overrideWithValue(
              (context, documentId, page, excerpt) {
                openedDocId = documentId;
                openedPage = page;
              },
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Đúng 4/5 câu'), findsOneWidget);

      final chip = find.byType(CitationChip);
      await tester.scrollUntilVisible(
        chip,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();

      expect(find.byType(CitationBottomSheet), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('citation_open_page_button')));
      await tester.pumpAndSettle();

      expect(openedDocId, 'doc-java-oop-001');
      expect(openedPage, 42);
      expect(tester.takeException(), isNull);
    });
  }
}
