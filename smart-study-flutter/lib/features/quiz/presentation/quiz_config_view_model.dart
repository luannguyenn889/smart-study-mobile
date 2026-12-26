import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../../../core/widgets/ai/ai_picker_models.dart';
import '../../courses/data/course_model.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../data/quiz_models.dart';
import '../data/quiz_repository.dart';
import 'quiz_events.dart';
import 'quiz_ui_state.dart';

class QuizConfigViewModel extends AutoDisposeNotifier<QuizConfigUiState> {
  final EventController<QuizConfigEvent> _events =
      EventController<QuizConfigEvent>();

  bool _loaded = false;

  Stream<QuizConfigEvent> get events => _events.stream;

  @override
  QuizConfigUiState build() {
    ref.onDispose(_events.dispose);
    return const QuizConfigUiState();
  }

  Future<void> ensureLoaded({
    String? initialCourseId,
    String? initialDocumentId,
    String? initialTopic,
  }) async {
    if (_loaded) {
      applyInitialParams(
        courseId: initialCourseId,
        documentId: initialDocumentId,
        topic: initialTopic,
      );
      return;
    }
    _loaded = true;
    await refresh(
      initialCourseId: initialCourseId,
      initialDocumentId: initialDocumentId,
      initialTopic: initialTopic,
    );
  }

  Future<void> refresh({
    String? initialCourseId,
    String? initialDocumentId,
    String? initialTopic,
  }) async {
    final session = ref.read(sessionControllerProvider);
    final userId = session.user?.id;
    final genAtStart = session.sessionGeneration;

    if (userId == null || userId.isEmpty) {
      state = state.copyWith(
        isLoadingData: false,
        courses: const <CourseModel>[],
        documents: const <DocumentModel>[],
        quizzes: const <QuizModel>[],
        clearSelectedCourseId: true,
        selectedDocumentIds: const <String>[],
        clearLoadError: true,
      );
      return;
    }

    state = state.copyWith(
      isLoadingData: true,
      clearLoadError: true,
      clearGenerateError: true,
    );

    final courseRepo = ref.read(courseRepositoryProvider);
    final documentRepo = ref.read(documentRepositoryProvider);
    final quizRepo = ref.read(quizRepositoryProvider);

    final results = await Future.wait<Object>(<Future<Object>>[
      courseRepo.refresh(userId),
      documentRepo.refresh(userId),
      quizRepo.listQuizzes(),
    ]);

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    final courseResult = results[0] as Result<List<CourseModel>>;
    final docResult = results[1] as Result<List<DocumentModel>>;
    final quizResult = results[2] as Result<List<QuizModel>>;

    List<CourseModel> courses = state.courses;
    List<DocumentModel> docs = state.documents;
    List<QuizModel> quizzes = state.quizzes;
    String? loadError;

    switch (courseResult) {
      case Success<List<CourseModel>>(:final data):
        courses = data;
      case Failure<List<CourseModel>>(:final error):
        try {
          final cached = await courseRepo.readCached(userId);
          if (cached.isNotEmpty) {
            courses = cached;
          } else {
            loadError = error.message;
          }
        } catch (_) {
          loadError = error.message;
        }
    }

    switch (docResult) {
      case Success<List<DocumentModel>>(:final data):
        docs = data;
      case Failure<List<DocumentModel>>(:final error):
        try {
          final cached = await documentRepo.readCached(userId);
          if (cached.isNotEmpty) {
            docs = cached;
          } else {
            loadError ??= error.message;
          }
        } catch (_) {
          loadError ??= error.message;
        }
    }

    switch (quizResult) {
      case Success<List<QuizModel>>(:final data):
        quizzes = data;
      case Failure<List<QuizModel>>(:final error):
        loadError ??= error.message;
    }

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    final nextCourseId = _resolveCourseId(
      preferred: initialCourseId ?? state.selectedCourseId,
      courses: courses,
    );
    final nextDocIds = _resolveDocumentIds(
      preferredSingle: initialDocumentId,
      existing: state.selectedDocumentIds,
      courseId: nextCourseId,
      documents: docs,
    );

    state = state.copyWith(
      isLoadingData: false,
      loadError: loadError,
      clearLoadError: loadError == null,
      courses: courses,
      documents: docs,
      quizzes: quizzes,
      selectedCourseId: nextCourseId,
      clearSelectedCourseId: nextCourseId == null,
      selectedDocumentIds: nextDocIds,
      topic: initialTopic != null && initialTopic.trim().isNotEmpty
          ? initialTopic.trim()
          : state.topic,
    );
  }

  void applyInitialParams({
    String? courseId,
    String? documentId,
    String? topic,
  }) {
    final hasCourse = courseId != null && courseId.isNotEmpty;
    final hasDoc = documentId != null && documentId.isNotEmpty;
    final hasTopic = topic != null && topic.trim().isNotEmpty;
    if (!hasCourse && !hasDoc && !hasTopic) return;

    final nextCourseId = hasCourse
        ? _resolveCourseId(preferred: courseId, courses: state.courses)
        : state.selectedCourseId;

    final nextDocIds = hasDoc
        ? _resolveDocumentIds(
            preferredSingle: documentId,
            existing: const <String>[],
            courseId: nextCourseId,
            documents: state.documents,
          )
        : state.selectedDocumentIds;

    state = state.copyWith(
      selectedCourseId: nextCourseId,
      clearSelectedCourseId: nextCourseId == null,
      selectedDocumentIds: nextDocIds,
      topic: hasTopic ? topic.trim() : state.topic,
      clearGenerateError: true,
    );
  }

  void updateSelection(CourseDocumentSelection selection) {
    state = state.copyWith(
      selectedCourseId: selection.courseId,
      selectedDocumentIds: selection.documentIds,
      clearGenerateError: true,
    );
  }

  void setNumQuestions(int value) {
    if (value < 1 || value > 20) {
      state = state.copyWith(
        numQuestionsError: 'Số câu hỏi phải từ 1 đến 20.',
      );
      return;
    }
    state = state.copyWith(
      numQuestions: value,
      clearNumQuestionsError: true,
      clearGenerateError: true,
    );
  }

  void setTopic(String value) {
    state = state.copyWith(
      topic: value,
      clearGenerateError: true,
    );
  }

  void setDifficulty(QuizDifficulty value) {
    state = state.copyWith(
      difficulty: value,
      clearGenerateError: true,
    );
  }

  void setHistoryCourseFilter(String? courseId) {
    state = state.copyWith(
      historyCourseFilterId: courseId,
      clearHistoryCourseFilterId: courseId == null || courseId.isEmpty,
    );
  }

  Future<void> generateQuiz() async {
    if (state.isGenerating) return;

    final courseId = state.selectedCourseId;
    if (courseId == null || courseId.isEmpty) {
      const msg = 'Vui lòng chọn môn học trước khi tạo bài trắc nghiệm.';
      state = state.copyWith(generateError: msg);
      _events.emit(const ShowQuizConfigMessage(message: msg, isError: true));
      return;
    }

    if (state.readyDocumentsForSelectedCourse.isEmpty) {
      const msg =
          'Môn học chưa có tài liệu đã phân tích (READY). Vui lòng tải lên hoặc chờ xử lý xong.';
      state = state.copyWith(generateError: msg);
      _events.emit(const ShowQuizConfigMessage(message: msg, isError: true));
      return;
    }

    if (state.numQuestions < 1 || state.numQuestions > 20) {
      state = state.copyWith(
        numQuestionsError: 'Số câu hỏi phải từ 1 đến 20.',
      );
      return;
    }

    final genAtStart = ref.read(sessionControllerProvider).sessionGeneration;
    state = state.copyWith(
      isGenerating: true,
      clearGenerateError: true,
      clearNumQuestionsError: true,
    );

    final trimmedTopic = state.topic.trim();
    final result = await ref.read(quizRepositoryProvider).generateQuiz(
          QuizGenerateRequest(
            courseId: courseId,
            documentIds: state.selectedDocumentIds.isEmpty
                ? null
                : state.selectedDocumentIds,
            topic: trimmedTopic.isEmpty ? null : trimmedTopic,
            numQuestions: state.numQuestions,
            difficulty: state.difficulty,
          ),
        );

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    switch (result) {
      case Success<QuizModel>(:final data):
        state = state.copyWith(
          isGenerating: false,
          quizzes: <QuizModel>[data, ...state.quizzes],
          clearGenerateError: true,
        );
        _events.emit(NavigateToQuizPlay(data));
      case Failure<QuizModel>(:final error):
        state = state.copyWith(
          isGenerating: false,
          generateError: error.message,
        );
        _events.emit(
          ShowQuizConfigMessage(message: error.message, isError: true),
        );
    }
  }

  void openExistingQuiz(QuizModel quiz) {
    _events.emit(NavigateToQuizPlay(quiz));
  }

  Future<void> deleteQuiz(QuizModel quiz) async {
    if (state.deletingQuizIds.contains(quiz.id)) return;
    final genAtStart = ref.read(sessionControllerProvider).sessionGeneration;
    state = state.copyWith(
      deletingQuizIds: <String>{...state.deletingQuizIds, quiz.id},
    );

    final result = await ref.read(quizRepositoryProvider).deleteQuiz(quiz.id);

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    final nextDeleting = <String>{...state.deletingQuizIds}..remove(quiz.id);
    switch (result) {
      case Success<void>():
        state = state.copyWith(
          deletingQuizIds: nextDeleting,
          quizzes: state.quizzes
              .where((item) => item.id != quiz.id)
              .toList(growable: false),
        );
        _events.emit(
          const ShowQuizConfigMessage(message: 'Đã xóa bài trắc nghiệm.'),
        );
      case Failure<void>(:final error):
        state = state.copyWith(deletingQuizIds: nextDeleting);
        _events.emit(
          ShowQuizConfigMessage(message: error.message, isError: true),
        );
    }
  }

  Future<void> reindexDocument(SelectableDocument document) async {
    if (state.reindexingDocumentIds.contains(document.id)) return;
    final genAtStart = ref.read(sessionControllerProvider).sessionGeneration;
    state = state.copyWith(
      reindexingDocumentIds: <String>{
        ...state.reindexingDocumentIds,
        document.id,
      },
    );

    final result =
        await ref.read(quizRepositoryProvider).reindexDocument(document.id);

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    final nextReindexing = <String>{...state.reindexingDocumentIds}
      ..remove(document.id);
    state = state.copyWith(reindexingDocumentIds: nextReindexing);

    switch (result) {
      case Success<void>():
        _events.emit(
          ShowQuizConfigMessage(
            message: 'Đã gửi yêu cầu phân tích lại "${document.filename}".',
          ),
        );
        await refresh();
      case Failure<void>(:final error):
        _events.emit(
          ShowQuizConfigMessage(message: error.message, isError: true),
        );
    }
  }

  String? _resolveCourseId({
    required String? preferred,
    required List<CourseModel> courses,
  }) {
    if (courses.isEmpty) return null;
    if (preferred != null && courses.any((c) => c.id == preferred)) {
      return preferred;
    }
    return courses.first.id;
  }

  List<String> _resolveDocumentIds({
    required String? preferredSingle,
    required List<String> existing,
    required String? courseId,
    required List<DocumentModel> documents,
  }) {
    if (courseId == null) return const <String>[];
    final readyIds = documents
        .where(
          (d) => d.courseId == courseId && d.status == DocumentStatus.ready,
        )
        .map((d) => d.id)
        .toSet();
    if (preferredSingle != null && readyIds.contains(preferredSingle)) {
      return <String>[preferredSingle];
    }
    return existing.where(readyIds.contains).toList(growable: false);
  }
}

final quizConfigViewModelProvider =
    AutoDisposeNotifierProvider<QuizConfigViewModel, QuizConfigUiState>(
  QuizConfigViewModel.new,
);
