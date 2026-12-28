import 'package:flutter/foundation.dart';

import '../../../core/widgets/ai/ai_picker_models.dart';
import '../../courses/data/course_model.dart';
import '../../documents/data/document_model.dart';
import '../data/models/flashcard_models.dart';

/// Trạng thái bất biến cho màn hình Trung tâm Flashcards (`FlashcardHubScreen`).
@immutable
class FlashcardHubUiState {
  const FlashcardHubUiState({
    this.courses = const <CourseModel>[],
    this.documents = const <DocumentModel>[],
    this.dueCards = const <FlashcardModel>[],
    this.selectedCourseId,
    this.selectedDocumentIds = const <String>[],
    this.dueCourseFilterId,
    this.numCards = 5,
    this.numCardsError,
    this.topic = '',
    this.isLoading = false,
    this.isRefreshing = false,
    this.isGenerating = false,
    this.loadError,
    this.generateError,
  });

  final List<CourseModel> courses;
  final List<DocumentModel> documents;
  final List<FlashcardModel> dueCards;
  final String? selectedCourseId;
  final List<String> selectedDocumentIds;
  final String? dueCourseFilterId;
  final int numCards;
  final String? numCardsError;
  final String topic;
  final bool isLoading;
  final bool isRefreshing;
  final bool isGenerating;
  final String? loadError;
  final String? generateError;

  CourseModel? get selectedCourse {
    if (selectedCourseId == null) return null;
    for (final c in courses) {
      if (c.id == selectedCourseId) return c;
    }
    return null;
  }

  CourseModel? courseById(String courseId) {
    for (final c in courses) {
      if (c.id == courseId) return c;
    }
    return null;
  }

  String courseNameFor(String courseId) =>
      courseById(courseId)?.name ?? 'Môn học';

  String? documentNameFor(String? documentId) {
    if (documentId == null || documentId.isEmpty) return null;
    for (final doc in documents) {
      if (doc.id == documentId) return doc.filename;
    }
    return null;
  }

  Map<String, String> get documentNameMap => Map<String, String>.unmodifiable({
    for (final doc in documents) doc.id: doc.filename,
  });

  List<DocumentModel> get readyDocumentsForSelectedCourse {
    if (selectedCourseId == null) return const <DocumentModel>[];
    return documents
        .where(
          (doc) =>
              doc.courseId == selectedCourseId &&
              doc.status == DocumentStatus.ready,
        )
        .toList(growable: false);
  }

  List<String> get selectedDocumentNames {
    if (selectedDocumentIds.isEmpty) return const <String>[];
    final readyById = {
      for (final doc in readyDocumentsForSelectedCourse) doc.id: doc.filename,
    };
    return selectedDocumentIds
        .map((id) => readyById[id])
        .whereType<String>()
        .toList(growable: false);
  }

  List<SelectableCourse> get selectableCourses => courses
      .map(
        (course) => SelectableCourse(
          id: course.id,
          name: course.name,
          description: course.description,
          documentCount: documents
              .where((d) => d.courseId == course.id)
              .length,
          colorHex: course.colorHex,
        ),
      )
      .toList(growable: false);

  List<SelectableDocument> get selectableDocuments => documents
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

  List<FlashcardModel> get filteredDueCards {
    if (dueCourseFilterId == null) return dueCards;
    return dueCards
        .where((card) => card.courseId == dueCourseFilterId)
        .toList(growable: false);
  }

  int dueCountForCourse(String courseId) =>
      dueCards.where((card) => card.courseId == courseId).length;

  bool get canGenerate =>
      !isGenerating &&
      selectedCourseId != null &&
      readyDocumentsForSelectedCourse.isNotEmpty &&
      numCards >= 1 &&
      numCards <= 20 &&
      numCardsError == null;

  FlashcardHubUiState copyWith({
    List<CourseModel>? courses,
    List<DocumentModel>? documents,
    List<FlashcardModel>? dueCards,
    String? selectedCourseId,
    bool clearSelectedCourse = false,
    List<String>? selectedDocumentIds,
    String? dueCourseFilterId,
    bool clearDueCourseFilter = false,
    int? numCards,
    String? numCardsError,
    bool clearNumCardsError = false,
    String? topic,
    bool? isLoading,
    bool? isRefreshing,
    bool? isGenerating,
    String? loadError,
    bool clearLoadError = false,
    String? generateError,
    bool clearGenerateError = false,
  }) {
    return FlashcardHubUiState(
      courses: courses ?? this.courses,
      documents: documents ?? this.documents,
      dueCards: dueCards ?? this.dueCards,
      selectedCourseId: clearSelectedCourse
          ? null
          : (selectedCourseId ?? this.selectedCourseId),
      selectedDocumentIds: selectedDocumentIds ?? this.selectedDocumentIds,
      dueCourseFilterId: clearDueCourseFilter
          ? null
          : (dueCourseFilterId ?? this.dueCourseFilterId),
      numCards: numCards ?? this.numCards,
      numCardsError: clearNumCardsError
          ? null
          : (numCardsError ?? this.numCardsError),
      topic: topic ?? this.topic,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isGenerating: isGenerating ?? this.isGenerating,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      generateError: clearGenerateError
          ? null
          : (generateError ?? this.generateError),
    );
  }
}

/// Trạng thái bất biến cho màn hình Ôn tập lật thẻ 3D (`FlashcardReviewScreen`).
@immutable
class FlashcardReviewUiState {
  const FlashcardReviewUiState({
    this.cards = const <FlashcardModel>[],
    this.currentIndex = 0,
    this.isFlipped = false,
    this.isLoading = false,
    this.isSubmittingRating = false,
    this.errorMessage,
    this.submitError,
    this.courseId,
    this.courseTitle,
    this.documentNameById = const <String, String>{},
    this.outcomesByCardId = const <String, FlashcardReviewOutcome>{},
    this.sessionStartedAt,
  });

  final List<FlashcardModel> cards;
  final int currentIndex;
  final bool isFlipped;
  final bool isLoading;
  final bool isSubmittingRating;
  final String? errorMessage;
  final String? submitError;
  final String? courseId;
  final String? courseTitle;
  final Map<String, String> documentNameById;
  final Map<String, FlashcardReviewOutcome> outcomesByCardId;
  final DateTime? sessionStartedAt;

  int get totalCards => cards.length;

  int get reviewedCount => outcomesByCardId.length;

  int get remainingCount {
    final remaining = cards.length - outcomesByCardId.length;
    return remaining < 0 ? 0 : remaining;
  }

  List<FlashcardReviewOutcome> get outcomes =>
      outcomesByCardId.values.toList(growable: false);

  Map<FlashcardRating, int> get ratingCounts {
    final counts = <FlashcardRating, int>{};
    for (final outcome in outcomesByCardId.values) {
      counts[outcome.rating] = (counts[outcome.rating] ?? 0) + 1;
    }
    return Map<FlashcardRating, int>.unmodifiable(counts);
  }

  bool get isEmptyDue => !isLoading && errorMessage == null && cards.isEmpty;

  bool get isCompleted =>
      cards.isNotEmpty && outcomesByCardId.length >= cards.length;

  bool get hasPrevious => currentIndex > 0;

  bool get hasNext => currentIndex >= 0 && currentIndex < cards.length - 1;

  bool get canShuffle =>
      cards.length > 1 && remainingCount > 1 && !isSubmittingRating;

  FlashcardModel? get currentCard {
    if (cards.isEmpty || currentIndex < 0 || currentIndex >= cards.length) {
      return null;
    }
    return cards[currentIndex];
  }

  FlashcardReviewOutcome? outcomeForCard(String cardId) =>
      outcomesByCardId[cardId];

  FlashcardReviewOutcome? get currentCardOutcome {
    final card = currentCard;
    if (card == null) return null;
    return outcomesByCardId[card.id];
  }

  /// Chỉ cho phép bấm 4 nút đánh giá SM-2 sau khi đã lật xem mặt sau.
  bool get canSubmitRating =>
      isFlipped && !isSubmittingRating && currentCard != null;

  double get progress {
    if (cards.isEmpty) return 0;
    final currentAlreadyReviewed = currentCardOutcome != null;
    final flipBonus = (!currentAlreadyReviewed && isFlipped) ? 0.5 : 0.0;
    return ((reviewedCount + flipBonus) / cards.length).clamp(0.0, 1.0);
  }

  String? get currentSourceDocumentName {
    final docId = currentCard?.sourceDocumentId;
    if (docId == null || docId.isEmpty) return null;
    return documentNameById[docId] ?? 'Tài liệu giáo trình';
  }

  FlashcardReviewUiState copyWith({
    List<FlashcardModel>? cards,
    int? currentIndex,
    bool? isFlipped,
    bool? isLoading,
    bool? isSubmittingRating,
    String? errorMessage,
    bool clearError = false,
    String? submitError,
    bool clearSubmitError = false,
    String? courseId,
    String? courseTitle,
    Map<String, String>? documentNameById,
    Map<String, FlashcardReviewOutcome>? outcomesByCardId,
    DateTime? sessionStartedAt,
  }) {
    return FlashcardReviewUiState(
      cards: cards ?? this.cards,
      currentIndex: currentIndex ?? this.currentIndex,
      isFlipped: isFlipped ?? this.isFlipped,
      isLoading: isLoading ?? this.isLoading,
      isSubmittingRating: isSubmittingRating ?? this.isSubmittingRating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      submitError: clearSubmitError ? null : (submitError ?? this.submitError),
      courseId: courseId ?? this.courseId,
      courseTitle: courseTitle ?? this.courseTitle,
      documentNameById: documentNameById ?? this.documentNameById,
      outcomesByCardId: outcomesByCardId ?? this.outcomesByCardId,
      sessionStartedAt: sessionStartedAt ?? this.sessionStartedAt,
    );
  }
}
