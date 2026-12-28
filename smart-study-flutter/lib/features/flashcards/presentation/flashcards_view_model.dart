import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/session_controller.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_repository.dart';
import '../data/flashcard_providers.dart';
import '../data/flashcard_repository.dart';
import '../data/models/flashcard_models.dart';
import 'flashcards_events.dart';
import 'flashcards_ui_state.dart';

/// ViewModel cho phiên ôn tập Flashcards & Spaced Repetition (SM-2).
///
/// Đảm bảo quy tắc UX (`design-rule.md` & `sprint-3.md`):
/// - Quản lý danh sách thẻ đến hạn, `isFlipped`, thẻ hiện tại, tiến độ và tổng kết phiên.
/// - Chỉ cho phép gửi đánh giá `again / hard / good / easy` sau khi đã lật xem mặt sau.
class FlashcardsViewModel extends AutoDisposeNotifier<FlashcardReviewUiState> {
  final EventController<FlashcardReviewEvent> _events =
      EventController<FlashcardReviewEvent>();

  Stream<FlashcardReviewEvent> get events => _events.stream;

  FlashcardRepository get _flashcardRepo =>
      ref.read(flashcardRepositoryProvider);
  CourseRepository get _courseRepo => ref.read(courseRepositoryProvider);
  DocumentRepository get _documentRepo => ref.read(documentRepositoryProvider);

  bool _initialized = false;

  @override
  FlashcardReviewUiState build() {
    ref.onDispose(_events.dispose);
    return const FlashcardReviewUiState(isLoading: true);
  }

  /// Khởi tạo phiên ôn tập bằng danh sách thẻ có sẵn hoặc tải từ API `GET /flashcards/review`.
  Future<void> initialize({
    String? courseId,
    String? courseTitle,
    List<FlashcardModel>? initialCards,
    Map<String, String>? documentNameById,
  }) async {
    if (_initialized) return;
    _initialized = true;

    if (initialCards != null) {
      state = FlashcardReviewUiState(
        cards: List<FlashcardModel>.unmodifiable(initialCards),
        currentIndex: 0,
        isFlipped: false,
        isLoading: false,
        courseId: courseId,
        courseTitle: courseTitle ?? 'Ôn tập Flashcards',
        documentNameById: Map<String, String>.unmodifiable(
          documentNameById ?? const <String, String>{},
        ),
        sessionStartedAt: DateTime.now().toUtc(),
      );
      if ((documentNameById == null || documentNameById.isEmpty) &&
          initialCards.isNotEmpty) {
        unawaited(_hydrateMetadata(courseId: courseId));
      }
      return;
    }

    await loadDueCards(courseId: courseId, courseTitle: courseTitle);
  }

  Future<void> loadDueCards({String? courseId, String? courseTitle}) async {
    final targetCourseId = courseId ?? state.courseId;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearSubmitError: true,
      courseId: targetCourseId,
      courseTitle: courseTitle ?? state.courseTitle,
    );

    try {
      final dueCards = await _flashcardRepo.getDueFlashcards(
        courseId: targetCourseId,
      );
      state = FlashcardReviewUiState(
        cards: List<FlashcardModel>.unmodifiable(dueCards),
        currentIndex: 0,
        isFlipped: false,
        isLoading: false,
        courseId: targetCourseId,
        courseTitle: courseTitle ?? state.courseTitle ?? 'Ôn tập Flashcards',
        documentNameById: state.documentNameById,
        sessionStartedAt: DateTime.now().toUtc(),
      );
      await _hydrateMetadata(courseId: targetCourseId);
    } on FlashcardRepositoryException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.message,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Không thể tải danh sách thẻ cần ôn. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _hydrateMetadata({String? courseId}) async {
    final userId = ref.read(sessionControllerProvider).user?.id;
    if (userId == null || userId.isEmpty) return;

    try {
      final cachedDocs = await _documentRepo.readCached(userId);
      final cachedCourses = await _courseRepo.readCached(userId);

      final docMap = <String, String>{
        ...state.documentNameById,
        for (final doc in cachedDocs) doc.id: doc.filename,
      };

      String? resolvedTitle = state.courseTitle;
      final effectiveCourseId =
          courseId ??
          (state.cards.isNotEmpty ? state.cards.first.courseId : null);
      if ((resolvedTitle == null ||
              resolvedTitle == 'Ôn tập Flashcards' ||
              resolvedTitle.isEmpty) &&
          effectiveCourseId != null) {
        for (final course in cachedCourses) {
          if (course.id == effectiveCourseId) {
            resolvedTitle = course.name;
            break;
          }
        }
      }

      state = state.copyWith(
        documentNameById: Map<String, String>.unmodifiable(docMap),
        courseTitle: resolvedTitle,
      );
    } catch (_) {
      // Metadata lookup is best-effort and must not fail the review flow.
    }
  }

  void flipCard() {
    if (state.currentCard == null || state.isSubmittingRating) return;
    state = state.copyWith(
      isFlipped: !state.isFlipped,
      clearSubmitError: true,
    );
  }

  void setFlipped(bool flipped) {
    if (state.currentCard == null || state.isSubmittingRating) return;
    if (state.isFlipped == flipped) return;
    state = state.copyWith(isFlipped: flipped, clearSubmitError: true);
  }

  /// Quay về thẻ trước đó mà không cần đánh giá thẻ hiện tại.
  void goToPrevious() {
    if (!state.hasPrevious || state.isSubmittingRating) return;
    jumpToIndex(state.currentIndex - 1);
  }

  /// Tạm chuyển sang thẻ kế tiếp mà không bắt buộc đánh giá ngay.
  void goToNext() {
    if (!state.hasNext || state.isSubmittingRating) return;
    jumpToIndex(state.currentIndex + 1);
  }

  /// Nhảy trực tiếp đến thẻ ở vị trí `index` (từ vuốt ngang hoặc Deck BottomSheet).
  void jumpToIndex(int index) {
    if (state.isSubmittingRating || state.cards.isEmpty) return;
    final clamped = index.clamp(0, state.cards.length - 1);
    if (clamped == state.currentIndex) return;
    state = state.copyWith(
      currentIndex: clamped,
      isFlipped: false,
      clearSubmitError: true,
    );
  }

  /// Trộn ngẫu nhiên các thẻ chưa ôn (giữ nguyên các thẻ đã ôn ở đầu bộ thẻ).
  void shuffleRemainingCards({math.Random? random}) {
    if (state.isSubmittingRating || state.cards.length < 2) return;

    final reviewed = <FlashcardModel>[];
    final unreviewed = <FlashcardModel>[];
    for (final card in state.cards) {
      if (state.outcomesByCardId.containsKey(card.id)) {
        reviewed.add(card);
      } else {
        unreviewed.add(card);
      }
    }

    if (unreviewed.length < 2) {
      _events.emit(
        const ShowFlashcardReviewMessage(
          'Cần ít nhất 2 thẻ chưa ôn để trộn.',
        ),
      );
      return;
    }

    final originalOrder = List<String>.generate(
      unreviewed.length,
      (i) => unreviewed[i].id,
    );
    final shuffled = List<FlashcardModel>.of(unreviewed)
      ..shuffle(random ?? math.Random());

    // Đảm bảo thứ tự thực sự thay đổi để người học thấy phản hồi rõ ràng.
    var isSameOrder = true;
    for (var i = 0; i < shuffled.length; i++) {
      if (shuffled[i].id != originalOrder[i]) {
        isSameOrder = false;
        break;
      }
    }
    if (isSameOrder) {
      final first = shuffled.removeAt(0);
      shuffled.add(first);
    }

    final combined = List<FlashcardModel>.unmodifiable([
      ...reviewed,
      ...shuffled,
    ]);
    state = state.copyWith(
      cards: combined,
      currentIndex: reviewed.length,
      isFlipped: false,
      clearSubmitError: true,
    );
    _events.emit(
      ShowFlashcardReviewMessage(
        'Đã trộn ${shuffled.length} thẻ chưa ôn.',
      ),
    );
  }

  int? _findNextUnreviewedIndex({
    required List<FlashcardModel> cards,
    required Map<String, FlashcardReviewOutcome> outcomesById,
    required int fromIndex,
  }) {
    for (var i = fromIndex + 1; i < cards.length; i++) {
      if (!outcomesById.containsKey(cards[i].id)) return i;
    }
    for (var i = 0; i < fromIndex; i++) {
      if (!outcomesById.containsKey(cards[i].id)) return i;
    }
    return null;
  }

  /// Gửi đánh giá SM-2 cho thẻ hiện tại. Bị chặn nếu người dùng chưa lật thẻ.
  Future<void> submitRating(FlashcardRating rating) async {
    final card = state.currentCard;
    if (card == null || !state.isFlipped || state.isSubmittingRating) {
      return;
    }

    state = state.copyWith(
      isSubmittingRating: true,
      clearSubmitError: true,
    );

    try {
      final updatedCard = await _flashcardRepo.reviewFlashcard(
        flashcardId: card.id,
        rating: rating,
      );

      final outcome = FlashcardReviewOutcome(
        card: card,
        rating: rating,
        updatedCard: updatedCard,
      );
      final nextOutcomesById = Map<String, FlashcardReviewOutcome>.from(
        state.outcomesByCardId,
      )..[card.id] = outcome;

      final nextUnreviewedIdx = _findNextUnreviewedIndex(
        cards: state.cards,
        outcomesById: nextOutcomesById,
        fromIndex: state.currentIndex,
      );
      final isSessionDone = nextUnreviewedIdx == null;

      final nextState = state.copyWith(
        currentIndex: nextUnreviewedIdx ?? state.currentIndex,
        isFlipped: false,
        isSubmittingRating: false,
        outcomesByCardId: Map<String, FlashcardReviewOutcome>.unmodifiable(
          nextOutcomesById,
        ),
        clearSubmitError: true,
      );
      state = nextState;

      // Làm mới cache số thẻ đến hạn trên Home & Hub.
      ref.invalidate(dueFlashcardsProvider);
      ref.invalidate(dueFlashcardsCountProvider);

      if (isSessionDone) {
        final startedAt = nextState.sessionStartedAt;
        final elapsed = startedAt == null
            ? Duration.zero
            : DateTime.now().toUtc().difference(startedAt);
        _events.emit(
          NavigateToFlashcardSummary(
            FlashcardSessionSummary(
              totalReviewed: nextState.reviewedCount,
              ratingCounts: nextState.ratingCounts,
              outcomes: nextState.outcomes,
              courseId: nextState.courseId ?? card.courseId,
              courseTitle: nextState.courseTitle,
              elapsed: elapsed.isNegative ? Duration.zero : elapsed,
            ),
          ),
        );
      } else {
        _events.emit(
          ShowFlashcardReviewMessage(
            '${rating.vietnameseLabel} • ${outcome.nextReviewSummary}',
          ),
        );
      }
    } on FlashcardRepositoryException catch (error) {
      state = state.copyWith(
        isSubmittingRating: false,
        submitError: error.message,
      );
    } catch (_) {
      state = state.copyWith(
        isSubmittingRating: false,
        submitError: 'Không thể lưu đánh giá lúc này. Vui lòng thử lại.',
      );
    }
  }

  /// Mở đúng trang nguồn trong PDF Reader của TV3.
  void openCurrentSourcePdf() {
    final card = state.currentCard;
    if (card == null ||
        card.sourceDocumentId == null ||
        card.sourceDocumentId!.isEmpty) {
      _events.emit(
        const ShowFlashcardReviewMessage(
          'Thẻ này chưa gắn tài liệu nguồn.',
        ),
      );
      return;
    }

    final page = (card.sourcePage ?? 1).clamp(1, 999999);
    _events.emit(
      OpenFlashcardSourcePdf(
        documentId: card.sourceDocumentId!,
        page: page,
        excerpt: card.back,
      ),
    );
  }
}

final flashcardsViewModelProvider =
    AutoDisposeNotifierProvider<FlashcardsViewModel, FlashcardReviewUiState>(
      FlashcardsViewModel.new,
    );
