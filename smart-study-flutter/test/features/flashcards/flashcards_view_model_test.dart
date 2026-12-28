import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/storage_providers.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/fake_flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_providers.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/models/flashcard_models.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcards_events.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcards_hub_view_model.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcards_view_model.dart';

import '../../helpers/fakes.dart';

class _FakeCourseRepo implements CourseRepository {
  _FakeCourseRepo(this.items);
  final List<CourseModel> items;

  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async => items;

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      Success<List<CourseModel>>(items);

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) => throw UnimplementedError();
}

class _FakeDocumentRepo implements DocumentRepository {
  _FakeDocumentRepo(this.items);
  final List<DocumentModel> items;

  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async => items;

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async => Success<List<DocumentModel>>(items);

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

class _FailingGenerateFlashcardRepo extends FakeFlashcardRepository {
  @override
  Future<List<FlashcardModel>> generateFlashcards(
    FlashcardGenerateRequest request,
  ) async {
    throw const FlashcardRepositoryException(
      statusCode: 503,
      message: 'Hệ thống AI tạm thời quá tải.',
    );
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 28, 9);
  final sampleCourse = CourseModel(
    id: 'course-java-oop-001',
    userId: 'user-1',
    name: 'Java OOP',
    createdAt: now,
    updatedAt: now,
  );
  final sampleReadyDoc = DocumentModel(
    id: 'doc-java-oop-001',
    userId: 'user-1',
    courseId: 'course-java-oop-001',
    filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
    fileSizeBytes: 2048,
    pageCount: 84,
    chunkCount: 120,
    status: DocumentStatus.ready,
    createdAt: now,
    updatedAt: now,
  );
  final sampleProcessingDoc = DocumentModel(
    id: 'doc-processing-002',
    userId: 'user-1',
    courseId: 'course-java-oop-001',
    filename: 'Slide_Dang_Xu_Ly.pdf',
    fileSizeBytes: 1024,
    pageCount: 20,
    chunkCount: 0,
    status: DocumentStatus.processing,
    createdAt: now,
    updatedAt: now,
  );

  Future<ProviderContainer> createContainer({
    required FlashcardRepository flashcardRepo,
    List<DocumentModel>? docs,
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
        userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
        googleSignInServiceProvider.overrideWithValue(
          FakeGoogleSignInService(),
        ),
        courseRepositoryProvider.overrideWithValue(
          _FakeCourseRepo([sampleCourse]),
        ),
        documentRepositoryProvider.overrideWithValue(
          _FakeDocumentRepo(docs ?? [sampleReadyDoc, sampleProcessingDoc]),
        ),
        flashcardRepositoryProvider.overrideWithValue(flashcardRepo),
      ],
    );
    await container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(makeTestUser(id: 'user-1'));
    return container;
  }

  test(
    'FlashcardHubViewModel validates 1..20 range, filters READY docs, and handles 503',
    () async {
      final container = await createContainer(
        flashcardRepo: _FailingGenerateFlashcardRepo(),
      );
      addTearDown(container.dispose);

      final vm = container.read(flashcardHubViewModelProvider.notifier);
      await vm.ensureLoaded();

      final loaded = container.read(flashcardHubViewModelProvider);
      expect(loaded.dueCards, hasLength(3));
      expect(loaded.readyDocumentsForSelectedCourse, hasLength(1));
      expect(loaded.readyDocumentsForSelectedCourse.first.id, 'doc-java-oop-001');

      // Out-of-range numCards rejected
      vm.setNumCards(0);
      expect(
        container.read(flashcardHubViewModelProvider).numCardsError,
        isNotNull,
      );
      expect(container.read(flashcardHubViewModelProvider).canGenerate, isFalse);

      vm.setNumCards(21);
      expect(
        container.read(flashcardHubViewModelProvider).numCardsError,
        isNotNull,
      );

      // Valid range enables generation; 503 sets friendly error without crashing
      vm.setNumCards(6);
      expect(container.read(flashcardHubViewModelProvider).canGenerate, isTrue);

      await vm.generateFlashcards();
      final afterError = container.read(flashcardHubViewModelProvider);
      expect(afterError.isGenerating, isFalse);
      expect(afterError.generateError, contains('quá tải'));
    },
  );

  test(
    'FlashcardsViewModel locks rating before flip, updates schedule, and emits summary & PDF events',
    () async {
      final fakeRepo = FakeFlashcardRepository(clock: () => now);
      final container = await createContainer(flashcardRepo: fakeRepo);
      addTearDown(container.dispose);

      final vm = container.read(flashcardsViewModelProvider.notifier);
      final events = <FlashcardReviewEvent>[];
      final sub = vm.events.listen(events.add);
      addTearDown(sub.cancel);

      final due = await fakeRepo.getDueFlashcards();
      await vm.initialize(
        courseId: sampleCourse.id,
        courseTitle: sampleCourse.name,
        initialCards: due.take(2).toList(),
        documentNameById: {'doc-java-oop-001': 'Giao_trinh_Java_OOP_PTIT.pdf'},
      );

      // Locked before flip
      expect(container.read(flashcardsViewModelProvider).isFlipped, isFalse);
      expect(
        container.read(flashcardsViewModelProvider).canSubmitRating,
        isFalse,
      );
      await vm.submitRating(FlashcardRating.good);
      expect(container.read(flashcardsViewModelProvider).currentIndex, 0);

      // Open source PDF emits exact documentId and page
      vm.openCurrentSourcePdf();
      await Future<void>.delayed(Duration.zero);
      expect(
        events.whereType<OpenFlashcardSourcePdf>().single,
        isA<OpenFlashcardSourcePdf>()
            .having((e) => e.documentId, 'documentId', 'doc-java-oop-001')
            .having((e) => e.page, 'page', 28),
      );

      // Flip card 1 -> rate 'again' -> moves to card 2 & resets isFlipped
      vm.flipCard();
      expect(
        container.read(flashcardsViewModelProvider).canSubmitRating,
        isTrue,
      );
      await vm.submitRating(FlashcardRating.again);

      final afterFirst = container.read(flashcardsViewModelProvider);
      expect(afterFirst.currentIndex, 1);
      expect(afterFirst.isFlipped, isFalse);
      expect(afterFirst.outcomes, hasLength(1));
      expect(afterFirst.outcomes.first.nextReviewSummary, 'Ôn lại sau 10 phút');

      // Flip card 2 -> rate 'easy' -> emits NavigateToFlashcardSummary
      vm.flipCard();
      await vm.submitRating(FlashcardRating.easy);
      await Future<void>.delayed(Duration.zero);

      final summaryEvent = events
          .whereType<NavigateToFlashcardSummary>()
          .single;
      expect(summaryEvent.summary.totalReviewed, 2);
      expect(summaryEvent.summary.countFor(FlashcardRating.again), 1);
      expect(summaryEvent.summary.countFor(FlashcardRating.easy), 1);
      expect(summaryEvent.summary.recallRate, 50.0);
    },
  );

  test(
    'FlashcardsViewModel supports flexible navigation: prev/next, jump, out-of-order rating, re-rating, and shuffle',
    () async {
      final fakeRepo = FakeFlashcardRepository(clock: () => now);
      final container = await createContainer(flashcardRepo: fakeRepo);
      addTearDown(container.dispose);

      final vm = container.read(flashcardsViewModelProvider.notifier);
      final events = <FlashcardReviewEvent>[];
      final sub = vm.events.listen(events.add);
      addTearDown(sub.cancel);

      final due = await fakeRepo.getDueFlashcards();
      expect(due, hasLength(3));
      await vm.initialize(
        courseId: sampleCourse.id,
        courseTitle: sampleCourse.name,
        initialCards: due,
      );

      // Next / Prev resets isFlipped
      vm.flipCard();
      expect(container.read(flashcardsViewModelProvider).isFlipped, isTrue);
      vm.goToNext();
      expect(container.read(flashcardsViewModelProvider).currentIndex, 1);
      expect(container.read(flashcardsViewModelProvider).isFlipped, isFalse);

      vm.goToPrevious();
      expect(container.read(flashcardsViewModelProvider).currentIndex, 0);

      // Jump directly to card 2 and rate it -> wraps around to next unreviewed (card 0)
      vm.jumpToIndex(2);
      expect(container.read(flashcardsViewModelProvider).currentIndex, 2);
      vm.flipCard();
      await vm.submitRating(FlashcardRating.good);

      final afterOutOfOrder = container.read(flashcardsViewModelProvider);
      expect(afterOutOfOrder.reviewedCount, 1);
      expect(afterOutOfOrder.remainingCount, 2);
      expect(afterOutOfOrder.currentIndex, 0);

      // Shuffle remaining 2 unreviewed cards keeps reviewed card at index 0 and moves cursor to index 1
      final beforeUnreviewedIds = afterOutOfOrder.cards
          .where((c) => !afterOutOfOrder.outcomesByCardId.containsKey(c.id))
          .map((c) => c.id)
          .toList();
      vm.shuffleRemainingCards();
      final afterShuffle = container.read(flashcardsViewModelProvider);
      expect(afterShuffle.currentIndex, 1);
      final afterUnreviewedIds = afterShuffle.cards
          .skip(1)
          .map((c) => c.id)
          .toList();
      expect(afterUnreviewedIds, isNot(equals(beforeUnreviewedIds)));

      // Revisit already-reviewed card (index 0) and re-rate it -> no double count
      vm.jumpToIndex(0);
      expect(
        container.read(flashcardsViewModelProvider).currentCardOutcome?.rating,
        FlashcardRating.good,
      );
      vm.flipCard();
      await vm.submitRating(FlashcardRating.easy);
      final afterRerate = container.read(flashcardsViewModelProvider);
      expect(afterRerate.reviewedCount, 1);
      expect(afterRerate.ratingCounts[FlashcardRating.good], isNull);
      expect(afterRerate.ratingCounts[FlashcardRating.easy], 1);
      expect(afterRerate.currentIndex, 1);

      // Finish remaining 2 unreviewed cards -> emits summary with totalReviewed == 3
      vm.flipCard();
      await vm.submitRating(FlashcardRating.hard);
      vm.flipCard();
      await vm.submitRating(FlashcardRating.good);
      await Future<void>.delayed(Duration.zero);

      final summaryEvent = events
          .whereType<NavigateToFlashcardSummary>()
          .single;
      expect(summaryEvent.summary.totalReviewed, 3);
    },
  );
}
