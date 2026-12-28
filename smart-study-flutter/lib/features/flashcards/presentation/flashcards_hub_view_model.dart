import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../../../core/widgets/ai/ai_picker_models.dart';
import '../../courses/data/course_model.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../data/flashcard_providers.dart';
import '../data/flashcard_repository.dart';
import '../data/models/flashcard_models.dart';
import 'flashcards_events.dart';
import 'flashcards_ui_state.dart';

/// ViewModel cho màn hình `FlashcardHubScreen` (chọn môn/tài liệu sinh thẻ & xem thẻ đến hạn).
class FlashcardHubViewModel extends AutoDisposeNotifier<FlashcardHubUiState> {
  final EventController<FlashcardHubEvent> _events =
      EventController<FlashcardHubEvent>();

  Stream<FlashcardHubEvent> get events => _events.stream;

  FlashcardRepository get _flashcardRepo =>
      ref.read(flashcardRepositoryProvider);
  CourseRepository get _courseRepo => ref.read(courseRepositoryProvider);
  DocumentRepository get _documentRepo => ref.read(documentRepositoryProvider);

  bool _hasLoaded = false;

  @override
  FlashcardHubUiState build() {
    ref.onDispose(_events.dispose);
    return const FlashcardHubUiState(isLoading: true);
  }

  Future<void> ensureLoaded({
    String? initialCourseId,
    String? initialTopic,
  }) async {
    final cleanedTopic = initialTopic?.trim();
    if (_hasLoaded) {
      if (initialCourseId != null &&
          initialCourseId.isNotEmpty &&
          state.courses.any((c) => c.id == initialCourseId)) {
        state = state.copyWith(
          selectedCourseId: initialCourseId,
          dueCourseFilterId: initialCourseId,
          selectedDocumentIds: const <String>[],
          topic: cleanedTopic ?? state.topic,
          clearGenerateError: true,
        );
      } else if (cleanedTopic != null && cleanedTopic.isNotEmpty) {
        state = state.copyWith(topic: cleanedTopic, clearGenerateError: true);
      }
      return;
    }
    _hasLoaded = true;
    if (cleanedTopic != null && cleanedTopic.isNotEmpty) {
      state = state.copyWith(topic: cleanedTopic);
    }
    await load(initialCourseId: initialCourseId);
  }

  Future<void> load({String? initialCourseId, bool isRefresh = false}) async {
    final session = ref.read(sessionControllerProvider);
    final userId = session.user?.id;
    final generation = session.sessionGeneration;

    if (userId == null || userId.isEmpty) {
      state = const FlashcardHubUiState(
        isLoading: false,
        loadError: 'Vui lòng đăng nhập để sử dụng thẻ ghi nhớ.',
      );
      return;
    }

    if (!isRefresh) {
      state = state.copyWith(isLoading: true, clearLoadError: true);
      final cachedCourses = await _courseRepo.readCached(userId);
      final cachedDocs = await _documentRepo.readCached(userId);
      if (!_isCurrentSession(userId, generation)) return;
      if (cachedCourses.isNotEmpty || cachedDocs.isNotEmpty) {
        final resolvedCourseId = _resolveCourseId(
          cachedCourses,
          preferred: initialCourseId ?? state.selectedCourseId,
        );
        state = state.copyWith(
          courses: cachedCourses,
          documents: cachedDocs,
          selectedCourseId: resolvedCourseId,
          isLoading: false,
          isRefreshing: true,
        );
      }
    } else {
      state = state.copyWith(isRefreshing: true, clearLoadError: true);
    }

    try {
      final coursesFuture = _courseRepo.refresh(userId);
      final docsFuture = _documentRepo.refresh(userId);
      final dueFuture = _flashcardRepo.getDueFlashcards();

      final courseRes = await coursesFuture;
      final docRes = await docsFuture;
      final dueCards = await dueFuture;
      if (!_isCurrentSession(userId, generation)) return;

      final courses = switch (courseRes) {
        Success<List<CourseModel>>(:final data) => data,
        Failure<List<CourseModel>>() => await _courseRepo.readCached(userId),
      };
      final docs = switch (docRes) {
        Success<List<DocumentModel>>(:final data) => data,
        Failure<List<DocumentModel>>() => await _documentRepo.readCached(
          userId,
        ),
      };
      if (!_isCurrentSession(userId, generation)) return;

      final resolvedCourseId = _resolveCourseId(
        courses,
        preferred: initialCourseId ?? state.selectedCourseId,
      );
      final validDocIds = _filterValidSelectedDocs(
        docs,
        courseId: resolvedCourseId,
        currentSelected: state.selectedDocumentIds,
      );

      final resolvedFilter =
          initialCourseId != null &&
              courses.any((c) => c.id == initialCourseId)
          ? initialCourseId
          : (state.dueCourseFilterId != null &&
                    courses.any((c) => c.id == state.dueCourseFilterId)
                ? state.dueCourseFilterId
                : null);

      state = state.copyWith(
        courses: courses,
        documents: docs,
        dueCards: dueCards,
        selectedCourseId: resolvedCourseId,
        clearSelectedCourse: resolvedCourseId == null,
        selectedDocumentIds: validDocIds,
        dueCourseFilterId: resolvedFilter,
        clearDueCourseFilter: resolvedFilter == null,
        isLoading: false,
        isRefreshing: false,
        clearLoadError: true,
      );
    } on FlashcardRepositoryException catch (error) {
      if (!_isCurrentSession(userId, generation)) return;
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        loadError: error.message,
      );
    } catch (_) {
      if (!_isCurrentSession(userId, generation)) return;
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        loadError: 'Không thể tải dữ liệu Flashcards. Vui lòng thử lại.',
      );
    }
  }

  Future<void> refresh() => load(isRefresh: true);

  void updateSelection(CourseDocumentSelection selection) {
    final validDocIds = _filterValidSelectedDocs(
      state.documents,
      courseId: selection.courseId,
      currentSelected: selection.documentIds,
    );
    state = state.copyWith(
      selectedCourseId: selection.courseId,
      selectedDocumentIds: validDocIds,
      clearGenerateError: true,
    );
  }

  void setDueCourseFilter(String? courseId) {
    if (courseId == null || state.dueCourseFilterId == courseId) {
      state = state.copyWith(clearDueCourseFilter: true);
    } else {
      state = state.copyWith(dueCourseFilterId: courseId);
    }
  }

  void setTopic(String value) {
    if (state.topic == value) return;
    state = state.copyWith(topic: value, clearGenerateError: true);
  }

  void setNumCards(int count) {
    if (count < 1 || count > 20) {
      state = state.copyWith(
        numCards: count,
        numCardsError: 'Số thẻ phải nằm trong khoảng từ 1 đến 20.',
      );
      return;
    }
    state = state.copyWith(
      numCards: count,
      clearNumCardsError: true,
      clearGenerateError: true,
    );
  }

  Future<void> generateFlashcards() async {
    if (state.isGenerating) return;

    final courseId = state.selectedCourseId;
    if (courseId == null || courseId.isEmpty) {
      state = state.copyWith(
        generateError: 'Vui lòng chọn một môn học trước khi tạo thẻ.',
      );
      return;
    }

    if (state.numCards < 1 || state.numCards > 20) {
      state = state.copyWith(
        numCardsError: 'Số thẻ phải nằm trong khoảng từ 1 đến 20.',
      );
      return;
    }

    final readyDocs = state.readyDocumentsForSelectedCourse;
    if (readyDocs.isEmpty) {
      state = state.copyWith(
        generateError:
            'Môn học này chưa có tài liệu đã phân tích xong (READY) để tạo thẻ.',
      );
      return;
    }

    final session = ref.read(sessionControllerProvider);
    final userId = session.user?.id;
    final generation = session.sessionGeneration;

    state = state.copyWith(
      isGenerating: true,
      clearGenerateError: true,
      clearNumCardsError: true,
    );

    try {
      final selectedDocIds = state.selectedDocumentIds.isEmpty
          ? null
          : state.selectedDocumentIds;
      final trimmedTopic = state.topic.trim();
      final generated = await _flashcardRepo.generateFlashcards(
        FlashcardGenerateRequest(
          courseId: courseId,
          documentIds: selectedDocIds,
          numCards: state.numCards,
          topic: trimmedTopic.isEmpty ? null : trimmedTopic,
        ),
      );
      if (userId != null && !_isCurrentSession(userId, generation)) return;

      final mergedDue = <FlashcardModel>[
        ...generated,
        ...state.dueCards.where(
          (existing) => !generated.any((item) => item.id == existing.id),
        ),
      ];
      state = state.copyWith(
        dueCards: List<FlashcardModel>.unmodifiable(mergedDue),
        isGenerating: false,
        clearGenerateError: true,
      );

      // Làm mới provider bàn giao cho Home (TV2) và Luyện tập (TV1).
      ref.invalidate(dueFlashcardsProvider);
      ref.invalidate(dueFlashcardsCountProvider);

      _events.emit(
        ShowFlashcardHubMessage(
          'Đã tạo ${generated.length} thẻ ghi nhớ mới!',
        ),
      );
      final baseCourseName = state.courseNameFor(courseId);
      final reviewTitle = trimmedTopic.isNotEmpty
          ? '$baseCourseName • $trimmedTopic'
          : baseCourseName;
      _events.emit(
        NavigateToFlashcardReview(
          cards: generated,
          courseId: courseId,
          courseTitle: reviewTitle,
          documentNameById: state.documentNameMap,
        ),
      );
    } on FlashcardRepositoryException catch (error) {
      if (userId != null && !_isCurrentSession(userId, generation)) return;
      state = state.copyWith(
        isGenerating: false,
        generateError: error.message,
      );
    } catch (_) {
      if (userId != null && !_isCurrentSession(userId, generation)) return;
      state = state.copyWith(
        isGenerating: false,
        generateError:
            'Không thể tạo thẻ ghi nhớ lúc này. Vui lòng kiểm tra kết nối và thử lại.',
      );
    }
  }

  void startReview({String? courseId}) {
    final filterCourseId = courseId ?? state.dueCourseFilterId;
    final targetCards = filterCourseId == null
        ? state.dueCards
        : state.dueCards
              .where((card) => card.courseId == filterCourseId)
              .toList(growable: false);

    if (targetCards.isEmpty) {
      _events.emit(
        const ShowFlashcardHubMessage(
          'Hiện không có thẻ nào đến hạn ôn tập.',
        ),
      );
      return;
    }

    final resolvedCourseTitle = filterCourseId != null
        ? state.courseNameFor(filterCourseId)
        : (targetCards.map((c) => c.courseId).toSet().length == 1
              ? state.courseNameFor(targetCards.first.courseId)
              : 'Ôn tập hôm nay');

    _events.emit(
      NavigateToFlashcardReview(
        cards: targetCards,
        courseId: filterCourseId,
        courseTitle: resolvedCourseTitle,
        documentNameById: state.documentNameMap,
      ),
    );
  }

  String? _resolveCourseId(
    List<CourseModel> courses, {
    String? preferred,
  }) {
    if (preferred != null && courses.any((c) => c.id == preferred)) {
      return preferred;
    }
    return courses.isNotEmpty ? courses.first.id : null;
  }

  List<String> _filterValidSelectedDocs(
    List<DocumentModel> docs, {
    required String? courseId,
    required List<String> currentSelected,
  }) {
    if (courseId == null || currentSelected.isEmpty) {
      return const <String>[];
    }
    final readyIds = docs
        .where(
          (doc) =>
              doc.courseId == courseId && doc.status == DocumentStatus.ready,
        )
        .map((doc) => doc.id)
        .toSet();
    return currentSelected.where(readyIds.contains).toList(growable: false);
  }

  bool _isCurrentSession(String userId, int generation) {
    final session = ref.read(sessionControllerProvider);
    return session.isAuthenticated &&
        session.user?.id == userId &&
        session.sessionGeneration == generation;
  }
}

final flashcardHubViewModelProvider =
    AutoDisposeNotifierProvider<FlashcardHubViewModel, FlashcardHubUiState>(
      FlashcardHubViewModel.new,
    );
