import 'package:flutter/foundation.dart';

import '../../../core/widgets/ai/ai_picker_models.dart';
import '../../courses/data/course_model.dart';
import '../../documents/data/document_model.dart';
import '../data/quiz_models.dart';

@immutable
class QuizConfigUiState {
  const QuizConfigUiState({
    this.isLoadingData = false,
    this.loadError,
    this.courses = const <CourseModel>[],
    this.documents = const <DocumentModel>[],
    this.quizzes = const <QuizModel>[],
    this.selectedCourseId,
    this.selectedDocumentIds = const <String>[],
    this.numQuestions = 5,
    this.topic = '',
    this.difficulty = QuizDifficulty.mixed,
    this.numQuestionsError,
    this.isGenerating = false,
    this.generateError,
    this.historyCourseFilterId,
    this.deletingQuizIds = const <String>{},
    this.reindexingDocumentIds = const <String>{},
  });

  final bool isLoadingData;
  final String? loadError;
  final List<CourseModel> courses;
  final List<DocumentModel> documents;
  final List<QuizModel> quizzes;
  final String? selectedCourseId;
  final List<String> selectedDocumentIds;
  final int numQuestions;
  final String topic;
  final QuizDifficulty difficulty;
  final String? numQuestionsError;
  final bool isGenerating;
  final String? generateError;
  final String? historyCourseFilterId;
  final Set<String> deletingQuizIds;
  final Set<String> reindexingDocumentIds;

  CourseModel? courseById(String courseId) {
    for (final course in courses) {
      if (course.id == courseId) return course;
    }
    return null;
  }

  List<QuizModel> get filteredQuizzes {
    final filterId = historyCourseFilterId;
    if (filterId == null || filterId.isEmpty) return quizzes;
    return quizzes
        .where((q) => q.courseId == filterId)
        .toList(growable: false);
  }

  CourseModel? get selectedCourse {
    if (selectedCourseId == null) return null;
    for (final course in courses) {
      if (course.id == selectedCourseId) return course;
    }
    return null;
  }

  List<DocumentModel> get documentsForSelectedCourse {
    if (selectedCourseId == null) return const <DocumentModel>[];
    return documents
        .where((doc) => doc.courseId == selectedCourseId)
        .toList(growable: false);
  }

  List<DocumentModel> get readyDocumentsForSelectedCourse {
    return documentsForSelectedCourse
        .where((doc) => doc.status == DocumentStatus.ready)
        .toList(growable: false);
  }

  bool get canGenerate =>
      !isGenerating &&
      selectedCourseId != null &&
      readyDocumentsForSelectedCourse.isNotEmpty &&
      numQuestions >= 1 &&
      numQuestions <= 20;

  List<SelectableCourse> get selectableCourses {
    final counts = <String, int>{};
    for (final doc in documents) {
      counts[doc.courseId] = (counts[doc.courseId] ?? 0) + 1;
    }
    return courses
        .map(
          (course) => SelectableCourse(
            id: course.id,
            name: course.name,
            description: course.description,
            documentCount: counts[course.id] ?? 0,
          ),
        )
        .toList(growable: false);
  }

  List<SelectableDocument> get selectableDocuments {
    return documents
        .map(
          (doc) => SelectableDocument(
            id: doc.id,
            courseId: doc.courseId,
            filename: doc.filename,
            status: AiDocumentStatus.fromApiValue(doc.status.apiValue),
            pageCount: doc.pageCount,
            errorMessage: doc.errorMessage,
          ),
        )
        .toList(growable: false);
  }

  List<String> get selectedDocumentNames {
    if (selectedDocumentIds.isEmpty) return const <String>[];
    final idSet = selectedDocumentIds.toSet();
    return readyDocumentsForSelectedCourse
        .where((doc) => idSet.contains(doc.id))
        .map((doc) => doc.filename)
        .toList(growable: false);
  }

  QuizConfigUiState copyWith({
    bool? isLoadingData,
    String? loadError,
    bool clearLoadError = false,
    List<CourseModel>? courses,
    List<DocumentModel>? documents,
    List<QuizModel>? quizzes,
    String? selectedCourseId,
    bool clearSelectedCourseId = false,
    List<String>? selectedDocumentIds,
    int? numQuestions,
    String? topic,
    QuizDifficulty? difficulty,
    String? numQuestionsError,
    bool clearNumQuestionsError = false,
    bool? isGenerating,
    String? generateError,
    bool clearGenerateError = false,
    String? historyCourseFilterId,
    bool clearHistoryCourseFilterId = false,
    Set<String>? deletingQuizIds,
    Set<String>? reindexingDocumentIds,
  }) {
    return QuizConfigUiState(
      isLoadingData: isLoadingData ?? this.isLoadingData,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      courses: courses ?? this.courses,
      documents: documents ?? this.documents,
      quizzes: quizzes ?? this.quizzes,
      selectedCourseId: clearSelectedCourseId
          ? null
          : (selectedCourseId ?? this.selectedCourseId),
      selectedDocumentIds: selectedDocumentIds ?? this.selectedDocumentIds,
      numQuestions: numQuestions ?? this.numQuestions,
      topic: topic ?? this.topic,
      difficulty: difficulty ?? this.difficulty,
      numQuestionsError: clearNumQuestionsError
          ? null
          : (numQuestionsError ?? this.numQuestionsError),
      isGenerating: isGenerating ?? this.isGenerating,
      generateError:
          clearGenerateError ? null : (generateError ?? this.generateError),
      historyCourseFilterId: clearHistoryCourseFilterId
          ? null
          : (historyCourseFilterId ?? this.historyCourseFilterId),
      deletingQuizIds: deletingQuizIds ?? this.deletingQuizIds,
      reindexingDocumentIds:
          reindexingDocumentIds ?? this.reindexingDocumentIds,
    );
  }
}

@immutable
class QuizPlayUiState {
  const QuizPlayUiState({
    this.isLoading = false,
    this.loadError,
    this.quiz,
    this.currentIndex = 0,
    this.selectedAnswers = const <String, int>{},
    this.elapsedSeconds = 0,
    this.isSubmitting = false,
    this.submitError,
  });

  final bool isLoading;
  final String? loadError;
  final QuizModel? quiz;
  final int currentIndex;
  final Map<String, int> selectedAnswers;
  final int elapsedSeconds;
  final bool isSubmitting;
  final String? submitError;

  int get totalQuestions => quiz?.questions.length ?? 0;

  QuizQuestionModel? get currentQuestion {
    final questions = quiz?.questions;
    if (questions == null || questions.isEmpty) return null;
    if (currentIndex < 0 || currentIndex >= questions.length) return null;
    return questions[currentIndex];
  }

  int get answeredCount => selectedAnswers.length;

  int get unansweredCount {
    final total = totalQuestions;
    final left = total - answeredCount;
    return left < 0 ? 0 : left;
  }

  bool get allAnswered => totalQuestions > 0 && answeredCount >= totalQuestions;

  double get progress =>
      totalQuestions == 0 ? 0 : (currentIndex + 1) / totalQuestions;

  bool get isFirstQuestion => currentIndex <= 0;

  bool get isLastQuestion =>
      totalQuestions > 0 && currentIndex >= totalQuestions - 1;

  int? get selectedOptionForCurrent {
    final q = currentQuestion;
    if (q == null) return null;
    return selectedAnswers[q.id];
  }

  QuizPlayUiState copyWith({
    bool? isLoading,
    String? loadError,
    bool clearLoadError = false,
    QuizModel? quiz,
    int? currentIndex,
    Map<String, int>? selectedAnswers,
    int? elapsedSeconds,
    bool? isSubmitting,
    String? submitError,
    bool clearSubmitError = false,
  }) {
    return QuizPlayUiState(
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      quiz: quiz ?? this.quiz,
      currentIndex: currentIndex ?? this.currentIndex,
      selectedAnswers: selectedAnswers ?? this.selectedAnswers,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitError:
          clearSubmitError ? null : (submitError ?? this.submitError),
    );
  }
}

enum QuizReviewFilter {
  all('Tất cả'),
  wrongOnly('Câu sai'),
  correctOnly('Câu đúng');

  const QuizReviewFilter(this.label);
  final String label;
}

@immutable
class QuizResultUiState {
  const QuizResultUiState({
    required this.quiz,
    required this.result,
    required this.elapsedSeconds,
    this.filter = QuizReviewFilter.all,
  });

  final QuizModel quiz;
  final QuizSubmitResultModel result;
  final int elapsedSeconds;
  final QuizReviewFilter filter;

  int get wrongCount => result.totalQuestions - result.correctCount;

  List<QuestionReviewModel> get filteredReview {
    return switch (filter) {
      QuizReviewFilter.all => result.review,
      QuizReviewFilter.wrongOnly =>
        result.review.where((item) => !item.isCorrect).toList(growable: false),
      QuizReviewFilter.correctOnly =>
        result.review.where((item) => item.isCorrect).toList(growable: false),
    };
  }

  QuizResultUiState copyWith({
    QuizReviewFilter? filter,
  }) {
    return QuizResultUiState(
      quiz: quiz,
      result: result,
      elapsedSeconds: elapsedSeconds,
      filter: filter ?? this.filter,
    );
  }
}

String formatQuizDuration(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final minutes = (safe ~/ 60).toString().padLeft(2, '0');
  final seconds = (safe % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
