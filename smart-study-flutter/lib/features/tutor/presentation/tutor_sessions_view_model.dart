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
import '../data/chat_session_cache.dart';
import '../data/models/chat_models.dart';
import '../data/tutor_providers.dart';
import '../data/tutor_repository.dart';

@immutable
class TutorSessionsUiState {
  const TutorSessionsUiState({
    this.sessions = const [],
    this.courses = const [],
    this.documents = const [],
    this.selectedCourseFilterId,
    this.searchQuery = '',
    this.isLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.isOfflineCacheShown = false,
    this.reindexingDocumentIds = const <String>{},
  });

  final List<ChatSessionModel> sessions;
  final List<SelectableCourse> courses;
  final List<SelectableDocument> documents;
  final String? selectedCourseFilterId;
  final String searchQuery;
  final bool isLoading;
  final bool isRefreshing;
  final String? errorMessage;
  final bool isOfflineCacheShown;
  final Set<String> reindexingDocumentIds;

  bool get hasActiveFilters =>
      selectedCourseFilterId != null || searchQuery.trim().isNotEmpty;

  List<ChatSessionModel> get filteredSessions {
    final query = searchQuery.trim().toLowerCase();
    return sessions.where((s) {
      if (selectedCourseFilterId != null &&
          s.courseId != selectedCourseFilterId) {
        return false;
      }
      if (query.isEmpty) return true;
      final matchesTitle = s.title.toLowerCase().contains(query);
      final matchesCourse = courseNameFor(s.courseId)
          .toLowerCase()
          .contains(query);
      return matchesTitle || matchesCourse;
    }).toList(growable: false);
  }

  String courseNameFor(String? courseId) {
    if (courseId == null) return 'Chung';
    for (final course in courses) {
      if (course.id == courseId) return course.name;
    }
    return 'Môn học';
  }

  TutorSessionsUiState copyWith({
    List<ChatSessionModel>? sessions,
    List<SelectableCourse>? courses,
    List<SelectableDocument>? documents,
    String? selectedCourseFilterId,
    bool clearCourseFilter = false,
    String? searchQuery,
    bool? isLoading,
    bool? isRefreshing,
    String? errorMessage,
    bool clearError = false,
    bool? isOfflineCacheShown,
    Set<String>? reindexingDocumentIds,
  }) {
    return TutorSessionsUiState(
      sessions: sessions ?? this.sessions,
      courses: courses ?? this.courses,
      documents: documents ?? this.documents,
      selectedCourseFilterId: clearCourseFilter
          ? null
          : (selectedCourseFilterId ?? this.selectedCourseFilterId),
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isOfflineCacheShown: isOfflineCacheShown ?? this.isOfflineCacheShown,
      reindexingDocumentIds:
          reindexingDocumentIds ?? this.reindexingDocumentIds,
    );
  }
}

List<SelectableCourse> mapCoursesToSelectable(
  List<CourseModel> courses,
  List<DocumentModel> docs,
) {
  return courses
      .map(
        (course) => SelectableCourse(
          id: course.id,
          name: course.name,
          description: course.description,
          documentCount: docs.where((d) => d.courseId == course.id).length,
        ),
      )
      .toList(growable: false);
}

List<SelectableDocument> mapDocumentsToSelectable(List<DocumentModel> docs) {
  return docs
      .map(
        (doc) => SelectableDocument(
          id: doc.id,
          courseId: doc.courseId,
          filename: doc.filename,
          status: AiDocumentStatus.fromApiValue(doc.status.apiValue),
          pageCount: doc.pageCount,
          chunkCount: doc.chunkCount,
          errorMessage: doc.errorMessage,
        ),
      )
      .toList(growable: false);
}

class TutorSessionsViewModel extends ChangeNotifier {
  TutorSessionsViewModel({
    required TutorRepository tutorRepository,
    required ChatSessionCache sessionCache,
    required CourseRepository courseRepository,
    required DocumentRepository documentRepository,
    required String? Function() getUserId,
    required int Function() getSessionGeneration,
  }) : _tutorRepo = tutorRepository,
       _cache = sessionCache,
       _courseRepo = courseRepository,
       _documentRepo = documentRepository,
       _getUserId = getUserId,
       _getSessionGeneration = getSessionGeneration;

  final TutorRepository _tutorRepo;
  final ChatSessionCache _cache;
  final CourseRepository _courseRepo;
  final DocumentRepository _documentRepo;
  final String? Function() _getUserId;
  final int Function() _getSessionGeneration;

  TutorSessionsUiState _state = const TutorSessionsUiState(isLoading: true);
  Timer? _reindexPollTimer;
  int _reindexPollTicks = 0;
  bool _disposed = false;

  TutorSessionsUiState get state => _state;

  void _update(TutorSessionsUiState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void setCourseFilter(String? courseId) {
    if (courseId == null || _state.selectedCourseFilterId == courseId) {
      _update(_state.copyWith(clearCourseFilter: true));
    } else {
      _update(_state.copyWith(selectedCourseFilterId: courseId));
    }
  }

  void setSearchQuery(String query) {
    if (_state.searchQuery == query) return;
    _update(_state.copyWith(searchQuery: query));
  }

  void clearFilters() {
    _update(_state.copyWith(clearCourseFilter: true, searchQuery: ''));
  }

  Future<void> load({bool isRefresh = false}) async {
    final userId = _getUserId();
    final generation = _getSessionGeneration();
    if (userId == null || userId.isEmpty) {
      _update(
        const TutorSessionsUiState(
          isLoading: false,
          errorMessage: 'Vui lòng đăng nhập để xem lịch sử hỏi đáp AI.',
        ),
      );
      return;
    }

    if (!isRefresh) {
      _update(_state.copyWith(isLoading: true, clearError: true));
      // 1. Display cached sessions immediately (scoped strictly to userId)
      final cachedSessions = await _cache.readSessions(userId);
      final cachedCourses = await _courseRepo.readCached(userId);
      final cachedDocs = await _documentRepo.readCached(userId);
      if (_disposed || _getSessionGeneration() != generation) return;

      if (cachedSessions.isNotEmpty || cachedCourses.isNotEmpty) {
        _update(
          _state.copyWith(
            sessions: cachedSessions,
            courses: mapCoursesToSelectable(cachedCourses, cachedDocs),
            documents: mapDocumentsToSelectable(cachedDocs),
            isLoading: false,
            isRefreshing: true,
            isOfflineCacheShown: true,
          ),
        );
      }
    } else {
      _update(_state.copyWith(isRefreshing: true, clearError: true));
    }

    // 2. Refresh from backend
    try {
      final results = await Future.wait<Object>([
        _tutorRepo.getSessions(),
        _courseRepo.refresh(userId),
        _documentRepo.refresh(userId),
      ]);
      if (_disposed || _getSessionGeneration() != generation) return;

      final sessions = results[0] as List<ChatSessionModel>;
      final coursesRes = results[1] as Result<List<CourseModel>>;
      final docsRes = results[2] as Result<List<DocumentModel>>;

      final courses = switch (coursesRes) {
        Success<List<CourseModel>>(:final data) => data,
        Failure<List<CourseModel>>() => await _courseRepo.readCached(userId),
      };
      final docs = switch (docsRes) {
        Success<List<DocumentModel>>(:final data) => data,
        Failure<List<DocumentModel>>() => await _documentRepo.readCached(userId),
      };
      if (_disposed || _getSessionGeneration() != generation) return;

      _update(
        _state.copyWith(
          sessions: sessions,
          courses: mapCoursesToSelectable(courses, docs),
          documents: mapDocumentsToSelectable(docs),
          isLoading: false,
          isRefreshing: false,
          clearError: true,
          isOfflineCacheShown: false,
        ),
      );
    } on TutorRepositoryException catch (error) {
      if (_disposed || _getSessionGeneration() != generation) return;
      _update(
        _state.copyWith(
          isLoading: false,
          isRefreshing: false,
          errorMessage: _state.sessions.isEmpty ? error.message : null,
          isOfflineCacheShown: _state.sessions.isNotEmpty,
        ),
      );
    } catch (_) {
      if (_disposed || _getSessionGeneration() != generation) return;
      _update(
        _state.copyWith(
          isLoading: false,
          isRefreshing: false,
          errorMessage: _state.sessions.isEmpty
              ? 'Không thể tải danh sách phiên hỏi đáp.'
              : null,
          isOfflineCacheShown: _state.sessions.isNotEmpty,
        ),
      );
    }
  }

  Future<String?> reindexDocument(
    String documentId, {
    Duration pollInterval = const Duration(seconds: 3),
  }) async {
    if (_state.reindexingDocumentIds.contains(documentId)) return null;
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

    _update(
      _state.copyWith(
        documents: optimisticDocs,
        reindexingDocumentIds: nextReindexing,
      ),
    );

    try {
      await _tutorRepo.reindexDocument(documentId);
      if (_disposed || _getSessionGeneration() != generation) return null;
      _startReindexPolling(generation: generation, pollInterval: pollInterval);
      return null;
    } on TutorRepositoryException catch (error) {
      if (_disposed || _getSessionGeneration() != generation) return null;
      final remaining = Set<String>.from(_state.reindexingDocumentIds)
        ..remove(documentId);
      _update(_state.copyWith(reindexingDocumentIds: remaining));
      await load(isRefresh: true);
      return error.message;
    } catch (_) {
      if (_disposed || _getSessionGeneration() != generation) return null;
      final remaining = Set<String>.from(_state.reindexingDocumentIds)
        ..remove(documentId);
      _update(_state.copyWith(reindexingDocumentIds: remaining));
      await load(isRefresh: true);
      return 'Không thể lập chỉ mục lại tài liệu. Vui lòng thử lại.';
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
      for (final docId in List<String>.from(tracked)) {
        for (final doc in refreshedDocs) {
          if (doc.id == docId &&
              (doc.status == AiDocumentStatus.ready ||
                  doc.status == AiDocumentStatus.failed)) {
            tracked.remove(docId);
          }
        }
      }

      _update(
        _state.copyWith(
          documents: refreshedDocs,
          reindexingDocumentIds: tracked,
        ),
      );

      if (tracked.isEmpty) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _reindexPollTimer?.cancel();
    super.dispose();
  }
}

final tutorSessionsViewModelProvider =
    ChangeNotifierProvider.autoDispose<TutorSessionsViewModel>((ref) {
      final viewModel = TutorSessionsViewModel(
        tutorRepository: ref.watch(tutorRepositoryProvider),
        sessionCache: ref.watch(chatSessionCacheProvider),
        courseRepository: ref.watch(courseRepositoryProvider),
        documentRepository: ref.watch(documentRepositoryProvider),
        getUserId: () => ref.read(sessionControllerProvider).user?.id,
        getSessionGeneration: () =>
            ref.read(sessionControllerProvider).sessionGeneration,
      );
      return viewModel;
    });
