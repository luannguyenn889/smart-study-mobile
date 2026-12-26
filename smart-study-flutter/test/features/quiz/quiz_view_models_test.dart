import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_models.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_repository.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_config_view_model.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_events.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_play_view_model.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_result_view_model.dart';
import 'package:smart_study_flutter/features/quiz/presentation/quiz_ui_state.dart';

import '../../helpers/fakes.dart';

class _FakeCourseRepository implements CourseRepository {
  List<CourseModel> courses = <CourseModel>[];

  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async => courses;

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      Success<List<CourseModel>>(courses);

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

class _FakeDocumentRepository implements DocumentRepository {
  List<DocumentModel> documents = <DocumentModel>[];

  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async =>
      documents;

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async =>
      Success<List<DocumentModel>>(documents);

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

class _FakeQuizRepository implements QuizRepository {
  Result<QuizModel>? generateResult;
  Result<List<QuizModel>> listResult = const Success<List<QuizModel>>(<QuizModel>[]);
  Result<QuizModel>? getResult;
  Result<QuizSubmitResultModel>? submitResult;
  QuizGenerateRequest? lastGenerateRequest;
  List<QuizSubmitAnswer>? lastSubmittedAnswers;

  @override
  Future<Result<QuizModel>> generateQuiz(QuizGenerateRequest request) async {
    lastGenerateRequest = request;
    return generateResult!;
  }

  @override
  Future<Result<QuizModel>> getQuiz(String quizId) async => getResult!;

  @override
  Future<Result<List<QuizModel>>> listQuizzes({String? courseId}) async =>
      listResult;

  @override
  Future<Result<QuizSubmitResultModel>> submitQuiz({
    required String quizId,
    required List<QuizSubmitAnswer> answers,
  }) async {
    lastSubmittedAnswers = answers;
    return submitResult!;
  }

  Result<void> deleteResult = const Success<void>(null);
  Result<void> reindexResult = const Success<void>(null);
  String? lastDeletedQuizId;
  String? lastReindexedDocId;

  @override
  Future<Result<void>> deleteQuiz(String quizId) async {
    lastDeletedQuizId = quizId;
    return deleteResult;
  }

  @override
  Future<Result<void>> reindexDocument(String documentId) async {
    lastReindexedDocId = documentId;
    return reindexResult;
  }
}

QuizModel _makeQuiz({int count = 2}) {
  return QuizModel(
    id: 'quiz-1',
    courseId: 'course-1',
    title: 'Quiz: Java OOP',
    topic: 'Polymorphism',
    createdAt: DateTime.utc(2026, 12, 20),
    questions: List<QuizQuestionModel>.generate(
      count,
      (i) => QuizQuestionModel(
        id: 'q-${i + 1}',
        prompt: 'Câu hỏi ${i + 1}?',
        options: const <String>['A', 'B', 'C', 'D'],
        topic: 'OOP',
      ),
    ),
  );
}

QuizSubmitResultModel _makeSubmitResult() {
  return const QuizSubmitResultModel(
    attemptId: 'att-1',
    quizId: 'quiz-1',
    score: 50.0,
    correctCount: 1,
    totalQuestions: 2,
    review: <QuestionReviewModel>[
      QuestionReviewModel(
        questionId: 'q-1',
        prompt: 'Câu hỏi 1?',
        options: <String>['A', 'B', 'C', 'D'],
        selectedIndex: 0,
        correctIndex: 0,
        isCorrect: true,
        explanation: 'Đúng vì A.',
        sourceDocumentId: 'doc-1',
        sourceDocumentName: 'Java.pdf',
        sourcePage: 10,
      ),
      QuestionReviewModel(
        questionId: 'q-2',
        prompt: 'Câu hỏi 2?',
        options: <String>['A', 'B', 'C', 'D'],
        selectedIndex: 2,
        correctIndex: 1,
        isCorrect: false,
        explanation: 'Đáp án đúng là B.',
        sourceDocumentId: 'doc-1',
        sourceDocumentName: 'Java.pdf',
        sourcePage: 12,
      ),
    ],
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 20);

  group('QuizConfigViewModel', () {
    late _FakeCourseRepository courseRepo;
    late _FakeDocumentRepository docRepo;
    late _FakeQuizRepository quizRepo;
    late ProviderContainer container;

    setUp(() {
      courseRepo = _FakeCourseRepository()
        ..courses = <CourseModel>[
          CourseModel(
            id: 'course-1',
            userId: 'user-1',
            name: 'Java OOP',
            createdAt: now,
            updatedAt: now,
          ),
        ];
      docRepo = _FakeDocumentRepository()
        ..documents = <DocumentModel>[
          DocumentModel(
            id: 'doc-1',
            userId: 'user-1',
            courseId: 'course-1',
            filename: 'Java.pdf',
            fileSizeBytes: 1024,
            pageCount: 20,
            chunkCount: 40,
            status: DocumentStatus.ready,
            createdAt: now,
            updatedAt: now,
          ),
        ];
      quizRepo = _FakeQuizRepository();
      container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          courseRepositoryProvider.overrideWithValue(courseRepo),
          documentRepositoryProvider.overrideWithValue(docRepo),
          quizRepositoryProvider.overrideWithValue(quizRepo),
        ],
      );
      container.read(sessionControllerProvider.notifier).onAuthenticated(
            makeTestUser(id: 'user-1'),
          );
    });

    tearDown(() => container.dispose());

    test('validates question count bounds 1..20', () async {
      container.listen(quizConfigViewModelProvider, (_, __) {});
      final vm = container.read(quizConfigViewModelProvider.notifier);
      await vm.ensureLoaded();

      vm.setNumQuestions(0);
      expect(
        container.read(quizConfigViewModelProvider).numQuestionsError,
        isNotNull,
      );

      vm.setNumQuestions(21);
      expect(
        container.read(quizConfigViewModelProvider).numQuestionsError,
        isNotNull,
      );

      vm.setNumQuestions(10);
      final state = container.read(quizConfigViewModelProvider);
      expect(state.numQuestions, 10);
      expect(state.numQuestionsError, isNull);
    });

    test('surfaces retryable error on 503 during generateQuiz', () async {
      container.listen(quizConfigViewModelProvider, (_, __) {});
      quizRepo.generateResult = const Failure<QuizModel>(
        ServiceUnavailableError(
          message:
              'Hệ thống AI tạm thời chưa thể tạo câu hỏi hợp lệ. Vui lòng thử lại.',
        ),
      );

      final vm = container.read(quizConfigViewModelProvider.notifier);
      await vm.ensureLoaded();
      await vm.generateQuiz();

      final state = container.read(quizConfigViewModelProvider);
      expect(state.isGenerating, isFalse);
      expect(state.generateError, contains('tạm thời'));
      expect(state.quizzes, isEmpty);
    });

    test('emits NavigateToQuizPlay and prepends history on success', () async {
      container.listen(quizConfigViewModelProvider, (_, __) {});
      final created = _makeQuiz(count: 5);
      quizRepo.generateResult = Success<QuizModel>(created);

      final events = <QuizConfigEvent>[];
      final vm = container.read(quizConfigViewModelProvider.notifier);
      final sub = vm.events.listen(events.add);

      await vm.ensureLoaded();
      vm.setTopic('  Polymorphism  ');
      await vm.generateQuiz();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(quizRepo.lastGenerateRequest?.topic, 'Polymorphism');
      expect(container.read(quizConfigViewModelProvider).quizzes, hasLength(1));
      expect(events.whereType<NavigateToQuizPlay>().single.quiz, created);
    });
  });

  group('QuizPlayViewModel', () {
    late _FakeQuizRepository quizRepo;
    late ProviderContainer container;

    setUp(() {
      quizRepo = _FakeQuizRepository();
      container = ProviderContainer(
        overrides: <Override>[
          tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
          userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
          quizRepositoryProvider.overrideWithValue(quizRepo),
        ],
      );
      container.read(sessionControllerProvider.notifier).onAuthenticated(
            makeTestUser(id: 'user-1'),
          );
    });

    tearDown(() => container.dispose());

    test('navigates questions, tracks timer, and submits answers', () async {
      final quiz = _makeQuiz(count: 2);
      container.listen(quizPlayViewModelProvider(quiz.id), (_, __) {});
      final expectedResult = _makeSubmitResult();
      quizRepo.submitResult = Success<QuizSubmitResultModel>(expectedResult);

      final events = <QuizPlayEvent>[];
      final vm = container.read(quizPlayViewModelProvider(quiz.id).notifier);
      final StreamSubscription<QuizPlayEvent> sub = vm.events.listen(events.add);

      await vm.initialize(initialQuiz: quiz);
      vm.selectOption(0);
      vm.tickSecondForTest();
      vm.nextQuestion();
      vm.selectOption(2);

      final beforeSubmit = container.read(quizPlayViewModelProvider(quiz.id));
      expect(beforeSubmit.currentIndex, 1);
      expect(beforeSubmit.answeredCount, 2);
      expect(beforeSubmit.elapsedSeconds, 1);

      await vm.submit();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(quizRepo.lastSubmittedAnswers, hasLength(2));
      final nav = events.whereType<NavigateToQuizResult>().single;
      expect(nav.args.result.score, 50.0);
      expect(nav.args.elapsedSeconds, 1);
    });

    test('keeps state and sets submitError when submit fails', () async {
      final quiz = _makeQuiz(count: 2);
      container.listen(quizPlayViewModelProvider(quiz.id), (_, __) {});
      quizRepo.submitResult = const Failure<QuizSubmitResultModel>(
        NetworkError(message: 'Mất kết nối mạng.'),
      );

      final vm = container.read(quizPlayViewModelProvider(quiz.id).notifier);
      await vm.initialize(initialQuiz: quiz);
      vm.selectOption(1);
      await vm.submit();

      final state = container.read(quizPlayViewModelProvider(quiz.id));
      expect(state.isSubmitting, isFalse);
      expect(state.submitError, 'Mất kết nối mạng.');
      expect(state.selectedAnswers['q-1'], 1);
    });
  });

  group('QuizResultViewModel', () {
    test('filters all, wrongOnly, and correctOnly accurately', () {
      final args = QuizResultArgs(
        quiz: _makeQuiz(count: 2),
        result: _makeSubmitResult(),
        elapsedSeconds: 45,
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final vm = container.read(quizResultViewModelProvider(args).notifier);
      expect(
        container.read(quizResultViewModelProvider(args)).filteredReview,
        hasLength(2),
      );

      vm.setFilter(QuizReviewFilter.wrongOnly);
      final wrong =
          container.read(quizResultViewModelProvider(args)).filteredReview;
      expect(wrong, hasLength(1));
      expect(wrong.single.questionId, 'q-2');

      vm.setFilter(QuizReviewFilter.correctOnly);
      final correct =
          container.read(quizResultViewModelProvider(args)).filteredReview;
      expect(correct, hasLength(1));
      expect(correct.single.questionId, 'q-1');
    });
  });
}
