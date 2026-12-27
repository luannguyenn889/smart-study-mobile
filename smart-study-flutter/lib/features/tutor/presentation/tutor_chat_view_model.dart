import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../../../core/widgets/ai/ai_picker_models.dart';
import '../../courses/data/course_model.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../data/models/chat_models.dart';
import '../data/tutor_providers.dart';
import '../data/tutor_repository.dart';
import 'tutor_sessions_view_model.dart';

@immutable
class TutorChatUiState {
  const TutorChatUiState({
    this.sessionId,
    this.courses = const [],
    this.documents = const [],
    this.selectedCourseId,
    this.selectedDocumentIds = const [],
    this.messages = const [],
    this.isLoadingHistory = false,
    this.isSending = false,
    this.errorMessage,
    this.lastFailedQuestion,
    this.fallbackMessageIds = const <String>{},
    this.pendingFeedbackMessageIds = const <String>{},
    this.reindexingDocumentIds = const <String>{},
  });

  final String? sessionId;
  final List<SelectableCourse> courses;
  final List<SelectableDocument> documents;
  final String? selectedCourseId;
  final List<String> selectedDocumentIds;
  final List<ChatMessageModel> messages;
  final bool isLoadingHistory;
  final bool isSending;
  final String? errorMessage;
  final String? lastFailedQuestion;
  final Set<String> fallbackMessageIds;
  final Set<String> pendingFeedbackMessageIds;
  final Set<String> reindexingDocumentIds;

  SelectableCourse? get selectedCourse {
    for (final c in courses) {
      if (c.id == selectedCourseId) return c;
    }
    return null;
  }

  List<SelectableDocument> get activeReadyDocuments {
    if (selectedCourseId == null) return const [];
    final ready = documents
        .where((d) => d.courseId == selectedCourseId && d.isSelectable)
        .toList(growable: false);
    if (selectedDocumentIds.isEmpty) return ready;
    return ready
        .where((d) => selectedDocumentIds.contains(d.id))
        .toList(growable: false);
  }

  TutorChatUiState copyWith({
    String? sessionId,
    List<SelectableCourse>? courses,
    List<SelectableDocument>? documents,
    String? selectedCourseId,
    List<String>? selectedDocumentIds,
    List<ChatMessageModel>? messages,
    bool? isLoadingHistory,
    bool? isSending,
    String? errorMessage,
    bool clearError = false,
    String? lastFailedQuestion,
    bool clearFailedQuestion = false,
    Set<String>? fallbackMessageIds,
    Set<String>? pendingFeedbackMessageIds,
    Set<String>? reindexingDocumentIds,
  }) {
    return TutorChatUiState(
      sessionId: sessionId ?? this.sessionId,
      courses: courses ?? this.courses,
      documents: documents ?? this.documents,
      selectedCourseId: selectedCourseId ?? this.selectedCourseId,
      selectedDocumentIds: selectedDocumentIds ?? this.selectedDocumentIds,
      messages: messages ?? this.messages,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      isSending: isSending ?? this.isSending,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastFailedQuestion: clearFailedQuestion
          ? null
          : (lastFailedQuestion ?? this.lastFailedQuestion),
      fallbackMessageIds: fallbackMessageIds ?? this.fallbackMessageIds,
      pendingFeedbackMessageIds:
          pendingFeedbackMessageIds ?? this.pendingFeedbackMessageIds,
      reindexingDocumentIds:
          reindexingDocumentIds ?? this.reindexingDocumentIds,
    );
  }
}

sealed class TutorChatEvent {
  const TutorChatEvent();
}

final class ShowTutorSnackBarEvent extends TutorChatEvent {
  const ShowTutorSnackBarEvent(this.message);

  final String message;
}

final class OpenPdfCitationEvent extends TutorChatEvent {
  const OpenPdfCitationEvent({
    required this.documentId,
    required this.page,
    required this.excerpt,
    this.chunkId,
  });

  final String documentId;
  final int page;
  final String excerpt;
  final String? chunkId;
}

class TutorChatViewModel extends ChangeNotifier {
  TutorChatViewModel({
    required TutorRepository tutorRepository,
    required CourseRepository courseRepository,
    required DocumentRepository documentRepository,
    required String? Function() getUserId,
    required int Function() getSessionGeneration,
  }) : _tutorRepo = tutorRepository,
       _courseRepo = courseRepository,
       _documentRepo = documentRepository,
       _getUserId = getUserId,
       _getSessionGeneration = getSessionGeneration;

  final TutorRepository _tutorRepo;
  final CourseRepository _courseRepo;
  final DocumentRepository _documentRepo;
  final String? Function() _getUserId;
  final int Function() _getSessionGeneration;

  final StreamController<TutorChatEvent> _eventController =
      StreamController<TutorChatEvent>.broadcast();

  TutorChatUiState _state = const TutorChatUiState();
  Timer? _reindexPollTimer;
  int _reindexPollTicks = 0;
  bool _disposed = false;

  TutorChatUiState get state => _state;
  Stream<TutorChatEvent> get events => _eventController.stream;

  void _update(TutorChatUiState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void _emit(TutorChatEvent event) {
    if (_disposed || _eventController.isClosed) return;
    _eventController.add(event);
  }

  Future<void> initialize({
    String? sessionId,
    String? courseId,
    List<String> documentIds = const [],
    String? initialPrompt,
  }) async {
    final userId = _getUserId();
    final generation = _getSessionGeneration();

    _update(
      _state.copyWith(
        sessionId: sessionId,
        selectedCourseId: courseId,
        selectedDocumentIds: List<String>.unmodifiable(documentIds),
        isLoadingHistory: sessionId != null,
        clearError: true,
      ),
    );

    if (userId != null && userId.isNotEmpty) {
      final cachedCourses = await _courseRepo.readCached(userId);
      final cachedDocs = await _documentRepo.readCached(userId);
      if (!_disposed && _getSessionGeneration() == generation) {
        final resolvedCourseId =
            _state.selectedCourseId ??
            (cachedCourses.isNotEmpty ? cachedCourses.first.id : null);
        _update(
          _state.copyWith(
            courses: mapCoursesToSelectable(cachedCourses, cachedDocs),
            documents: mapDocumentsToSelectable(cachedDocs),
            selectedCourseId: resolvedCourseId,
          ),
        );
      }

      final coursesRes = await _courseRepo.refresh(userId);
      final docsRes = await _documentRepo.refresh(userId);
      if (!_disposed && _getSessionGeneration() == generation) {
        final courses = switch (coursesRes) {
          Success<List<CourseModel>>(:final data) => data,
          Failure<List<CourseModel>>() => cachedCourses,
        };
        final docs = switch (docsRes) {
          Success<List<DocumentModel>>(:final data) => data,
          Failure<List<DocumentModel>>() => cachedDocs,
        };
        final resolvedCourseId =
            _state.selectedCourseId ??
            (courses.isNotEmpty ? courses.first.id : null);
        _update(
          _state.copyWith(
            courses: mapCoursesToSelectable(courses, docs),
            documents: mapDocumentsToSelectable(docs),
            selectedCourseId: resolvedCourseId,
          ),
        );
      }
    }

    if (sessionId != null) {
      try {
        final messages = await _tutorRepo.getSessionMessages(sessionId);
        if (_disposed || _getSessionGeneration() != generation) return;
        _update(
          _state.copyWith(
            messages: messages,
            isLoadingHistory: false,
            clearError: true,
          ),
        );
      } on TutorRepositoryException catch (error) {
        if (_disposed || _getSessionGeneration() != generation) return;
        _update(
          _state.copyWith(
            isLoadingHistory: false,
            errorMessage: error.message,
          ),
        );
      } catch (_) {
        if (_disposed || _getSessionGeneration() != generation) return;
        _update(
          _state.copyWith(
            isLoadingHistory: false,
            errorMessage: 'Không thể tải lịch sử trò chuyện.',
          ),
        );
      }
    } else if (initialPrompt != null && initialPrompt.trim().isNotEmpty) {
      await sendQuestion(initialPrompt);
    }
  }

  void applyContextSelection(CourseDocumentSelection selection) {
    _update(
      _state.copyWith(
        selectedCourseId: selection.courseId,
        selectedDocumentIds: List<String>.unmodifiable(selection.documentIds),
        clearError: true,
      ),
    );
    _emit(
      ShowTutorSnackBarEvent(
        selection.isAllReadyDocuments
            ? 'Đã chọn tất cả tài liệu sẵn sàng của môn.'
            : 'Đã chọn ${selection.documentIds.length} tài liệu PDF.',
      ),
    );
  }

  Future<void> sendQuestion(String rawQuestion) async {
    final question = rawQuestion.trim();
    if (question.isEmpty || _state.isSending) return;

    final courseId = _state.selectedCourseId;
    if (courseId == null || courseId.isEmpty) {
      _emit(
        const ShowTutorSnackBarEvent(
          'Vui lòng chọn môn học trước khi gửi câu hỏi.',
        ),
      );
      return;
    }

    final generation = _getSessionGeneration();
    final tempUserMsg = ChatMessageModel(
      id: 'local-user-${DateTime.now().microsecondsSinceEpoch}',
      sessionId: _state.sessionId ?? 'pending',
      role: 'user',
      content: question,
      createdAt: DateTime.now().toUtc(),
    );

    _update(
      _state.copyWith(
        messages: [..._state.messages, tempUserMsg],
        isSending: true,
        clearError: true,
        clearFailedQuestion: true,
      ),
    );

    try {
      final response = await _tutorRepo.ask(
        ChatRequest(
          question: question,
          courseId: courseId,
          documentIds: _state.selectedDocumentIds.isEmpty
              ? null
              : _state.selectedDocumentIds,
          sessionId: _state.sessionId,
        ),
      );
      if (_disposed || _getSessionGeneration() != generation) return;

      final assistantMsg = ChatMessageModel(
        id: response.messageId,
        sessionId: response.sessionId,
        role: 'assistant',
        content: response.answer,
        citations: response.citations,
        createdAt: DateTime.now().toUtc(),
      );

      final nextFallbacks = Set<String>.from(_state.fallbackMessageIds);
      if (response.fallback) {
        nextFallbacks.add(response.messageId);
      }

      _update(
        _state.copyWith(
          sessionId: response.sessionId,
          messages: [..._state.messages, assistantMsg],
          isSending: false,
          clearError: true,
          clearFailedQuestion: true,
          fallbackMessageIds: nextFallbacks,
        ),
      );
    } on TutorRepositoryException catch (error) {
      if (_disposed || _getSessionGeneration() != generation) return;
      _update(
        _state.copyWith(
          isSending: false,
          errorMessage: error.message,
          lastFailedQuestion: question,
        ),
      );
    } catch (_) {
      if (_disposed || _getSessionGeneration() != generation) return;
      _update(
        _state.copyWith(
          isSending: false,
          errorMessage: 'Không thể gửi câu hỏi. Vui lòng thử lại.',
          lastFailedQuestion: question,
        ),
      );
    }
  }

  Future<void> retryLastFailed() async {
    final failed = _state.lastFailedQuestion;
    if (failed == null || failed.isEmpty) return;
    // Remove duplicate trailing local user bubble before retrying cleanly
    final updatedMessages = List<ChatMessageModel>.from(_state.messages);
    if (updatedMessages.isNotEmpty &&
        updatedMessages.last.isUser &&
        updatedMessages.last.content == failed &&
        updatedMessages.last.id.startsWith('local-user-')) {
      updatedMessages.removeLast();
      _update(_state.copyWith(messages: updatedMessages));
    }
    await sendQuestion(failed);
  }

  Future<void> submitFeedback(
    String messageId,
    ChatFeedbackType feedback,
  ) async {
    if (_state.pendingFeedbackMessageIds.contains(messageId)) return;
    final generation = _getSessionGeneration();
    final pending = Set<String>.from(_state.pendingFeedbackMessageIds)
      ..add(messageId);
    _update(_state.copyWith(pendingFeedbackMessageIds: pending));

    try {
      final updated = await _tutorRepo.submitFeedback(
        messageId: messageId,
        feedback: feedback,
      );
      if (_disposed || _getSessionGeneration() != generation) return;

      final nextMessages = _state.messages
          .map((m) => m.id == messageId ? m.copyWith(feedback: updated.feedback) : m)
          .toList(growable: false);
      final nextPending = Set<String>.from(_state.pendingFeedbackMessageIds)
        ..remove(messageId);
      _update(
        _state.copyWith(
          messages: nextMessages,
          pendingFeedbackMessageIds: nextPending,
        ),
      );
      _emit(
        ShowTutorSnackBarEvent(
          feedback == ChatFeedbackType.helpful
              ? 'Cảm ơn đánh giá hữu ích của bạn!'
              : 'Đã ghi nhận phản hồi để cải thiện AI Gia sư.',
        ),
      );
    } on TutorRepositoryException catch (error) {
      if (_disposed || _getSessionGeneration() != generation) return;
      final nextPending = Set<String>.from(_state.pendingFeedbackMessageIds)
        ..remove(messageId);
      _update(_state.copyWith(pendingFeedbackMessageIds: nextPending));
      _emit(ShowTutorSnackBarEvent(error.message));
    } catch (_) {
      if (_disposed || _getSessionGeneration() != generation) return;
      final nextPending = Set<String>.from(_state.pendingFeedbackMessageIds)
        ..remove(messageId);
      _update(_state.copyWith(pendingFeedbackMessageIds: nextPending));
      _emit(const ShowTutorSnackBarEvent('Không thể gửi đánh giá lúc này.'));
    }
  }

  Future<void> reindexDocument(
    String documentId, {
    Duration pollInterval = const Duration(seconds: 3),
  }) async {
    if (_state.reindexingDocumentIds.contains(documentId)) return;
    final generation = _getSessionGeneration();
    final nextReindexing = Set<String>.from(_state.reindexingDocumentIds)
      ..add(documentId);
    final optimisticDocs = _state.documents
        .map(
          (doc) => doc.id == documentId
              ? SelectableDocument(
                  id: doc.id,
                  courseId: doc.courseId,
                  filename: doc.filename,
                  status: AiDocumentStatus.processing,
                  pageCount: doc.pageCount,
                  chunkCount: doc.chunkCount,
                  errorMessage: null,
                )
              : doc,
        )
        .toList(growable: false);
    final nextSelected = _state.selectedDocumentIds
        .where((id) => id != documentId)
        .toList(growable: false);

    _update(
      _state.copyWith(
        documents: optimisticDocs,
        selectedDocumentIds: nextSelected,
        reindexingDocumentIds: nextReindexing,
      ),
    );

    try {
      await _tutorRepo.reindexDocument(documentId);
      if (_disposed || _getSessionGeneration() != generation) return;
      _emit(
        const ShowTutorSnackBarEvent(
          'Đang lập chỉ mục lại tài liệu với mô hình RAG hiện tại...',
        ),
      );
      _startReindexPolling(generation: generation, pollInterval: pollInterval);
    } on TutorRepositoryException catch (error) {
      if (_disposed || _getSessionGeneration() != generation) return;
      final remaining = Set<String>.from(_state.reindexingDocumentIds)
        ..remove(documentId);
      _update(_state.copyWith(reindexingDocumentIds: remaining));
      await _refreshDocumentsSilently(generation);
      _emit(ShowTutorSnackBarEvent(error.message));
    } catch (_) {
      if (_disposed || _getSessionGeneration() != generation) return;
      final remaining = Set<String>.from(_state.reindexingDocumentIds)
        ..remove(documentId);
      _update(_state.copyWith(reindexingDocumentIds: remaining));
      await _refreshDocumentsSilently(generation);
      _emit(
        const ShowTutorSnackBarEvent(
          'Không thể lập chỉ mục lại tài liệu. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> _refreshDocumentsSilently(int generation) async {
    final userId = _getUserId();
    if (userId == null || userId.isEmpty) return;
    final res = await _documentRepo.refresh(userId);
    if (_disposed || _getSessionGeneration() != generation) return;
    if (res case Success<List<DocumentModel>>(:final data)) {
      _update(_state.copyWith(documents: mapDocumentsToSelectable(data)));
    }
  }

  void _startReindexPolling({
    required int generation,
    required Duration pollInterval,
  }) {
    _reindexPollTimer?.cancel();
    _reindexPollTicks = 0;
    _reindexPollTimer = Timer.periodic(pollInterval, (timer) async {
      _reindexPollTicks += 1;
      if (_disposed ||
          _getSessionGeneration() != generation ||
          _state.reindexingDocumentIds.isEmpty ||
          _reindexPollTicks > 120) {
        timer.cancel();
        return;
      }

      final userId = _getUserId();
      if (userId == null || userId.isEmpty) {
        timer.cancel();
        return;
      }

      final res = await _documentRepo.refresh(userId);
      if (_disposed || _getSessionGeneration() != generation) {
        timer.cancel();
        return;
      }
      if (res is! Success<List<DocumentModel>>) return;

      final refreshedDocs = mapDocumentsToSelectable(res.data);
      final tracked = Set<String>.from(_state.reindexingDocumentIds);
      final finished = <SelectableDocument>[];
      for (final docId in tracked) {
        for (final doc in refreshedDocs) {
          if (doc.id == docId &&
              (doc.status == AiDocumentStatus.ready ||
                  doc.status == AiDocumentStatus.failed)) {
            finished.add(doc);
          }
        }
      }

      for (final doc in finished) {
        tracked.remove(doc.id);
      }

      _update(
        _state.copyWith(
          documents: refreshedDocs,
          reindexingDocumentIds: tracked,
        ),
      );

      for (final doc in finished) {
        _emit(
          ShowTutorSnackBarEvent(
            doc.status == AiDocumentStatus.ready
                ? 'Đã lập chỉ mục lại "${doc.filename}" (${doc.chunkCount} đoạn RAG).'
                : 'Lập chỉ mục lại "${doc.filename}" thất bại.',
          ),
        );
      }

      if (tracked.isEmpty) {
        timer.cancel();
      }
    });
  }

  void openCitationPage({
    required String documentId,
    required int page,
    required String excerpt,
    String? chunkId,
  }) {
    _emit(
      OpenPdfCitationEvent(
        documentId: documentId,
        page: page,
        excerpt: excerpt,
        chunkId: chunkId,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _reindexPollTimer?.cancel();
    _eventController.close();
    super.dispose();
  }
}

final tutorChatViewModelProvider =
    ChangeNotifierProvider.autoDispose<TutorChatViewModel>((ref) {
      return TutorChatViewModel(
        tutorRepository: ref.watch(tutorRepositoryProvider),
        courseRepository: ref.watch(courseRepositoryProvider),
        documentRepository: ref.watch(documentRepositoryProvider),
        getUserId: () => ref.read(sessionControllerProvider).user?.id,
        getSessionGeneration: () =>
            ref.read(sessionControllerProvider).sessionGeneration,
      );
    });
