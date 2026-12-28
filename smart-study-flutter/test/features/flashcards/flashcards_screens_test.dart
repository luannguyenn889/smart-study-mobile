import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/flashcards/data/models/flashcard_models.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcard_hub_screen.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcard_review_screen.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcard_summary_screen.dart';
import 'package:smart_study_flutter/features/flashcards/presentation/flashcards_ui_state.dart';

import '../../helpers/widget_test_harness.dart';

Future<void> _pumpWithTheme(
  WidgetTester tester,
  Widget child, {
  required Brightness brightness,
  double textScale = 1.3,
  bool disableAnimations = false,
}) async {
  const size = Size(360, 800);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? SmartStudyTheme.dark
          : SmartStudyTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 28, 9);
  final sampleCourse = CourseModel(
    id: 'c-1',
    userId: 'u-1',
    name: 'Java OOP',
    createdAt: now,
    updatedAt: now,
  );
  final sampleDoc = DocumentModel(
    id: 'doc-1',
    userId: 'u-1',
    courseId: 'c-1',
    filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
    fileSizeBytes: 2048,
    pageCount: 84,
    chunkCount: 100,
    status: DocumentStatus.ready,
    createdAt: now,
    updatedAt: now,
  );
  final sampleCard = FlashcardModel(
    id: 'fc-1',
    courseId: 'c-1',
    front: 'Encapsulation là gì?',
    back: 'Ẩn dữ liệu nội bộ qua private và cung cấp getter/setter public.',
    sourceDocumentId: 'doc-1',
    sourcePage: 28,
    easeFactor: 2.5,
    intervalDays: 1,
    repetitions: 0,
    nextReviewAt: now,
  );

  for (final brightness in Brightness.values) {
    final mode = brightness.name;

    testWidgets(
      'FlashcardHubView renders 4 states and 503 error banner ($mode, 360dp, 1.3x)',
      (tester) async {
        // Loading
        await _pumpWithTheme(
          tester,
          FlashcardHubView(
            uiState: const FlashcardHubUiState(isLoading: true),
            onRefresh: () async {},
            onStartReview: () {},
            onSelectDueCourseFilter: (_) {},
            onOpenPicker: () {},
            onNumCardsChanged: (_) {},
            onGenerate: () {},
          ),
          brightness: brightness,
        );
        await tester.pump();
        expect(find.byType(LoadingSkeleton), findsWidgets);

        // Empty
        await _pumpWithTheme(
          tester,
          FlashcardHubView(
            uiState: const FlashcardHubUiState(),
            onRefresh: () async {},
            onStartReview: () {},
            onSelectDueCourseFilter: (_) {},
            onOpenPicker: () {},
            onNumCardsChanged: (_) {},
            onGenerate: () {},
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        expect(find.text('Chưa có môn học nào'), findsOneWidget);

        // Error
        await _pumpWithTheme(
          tester,
          FlashcardHubView(
            uiState: const FlashcardHubUiState(loadError: 'Mất kết nối mạng.'),
            onRefresh: () async {},
            onStartReview: () {},
            onSelectDueCourseFilter: (_) {},
            onOpenPicker: () {},
            onNumCardsChanged: (_) {},
            onGenerate: () {},
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        expect(find.text('Mất kết nối mạng.'), findsOneWidget);

        // Success with due cards + 503 generate error banner
        await _pumpWithTheme(
          tester,
          FlashcardHubView(
            uiState: FlashcardHubUiState(
              courses: [sampleCourse],
              documents: [sampleDoc],
              dueCards: [sampleCard],
              selectedCourseId: 'c-1',
              generateError: 'Hệ thống AI tạm thời bận.',
            ),
            onRefresh: () async {},
            onStartReview: () {},
            onSelectDueCourseFilter: (_) {},
            onOpenPicker: () {},
            onNumCardsChanged: (_) {},
            onGenerate: () {},
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();

        expect(find.text('1 thẻ cần ôn hôm nay'), findsOneWidget);
        expect(find.byKey(const ValueKey('flashcard_topic_field')), findsOneWidget);
        expectMinTouchTarget(
          tester,
          find.byKey(const ValueKey('flashcard_start_review_button')),
        );
        final retryBanner = find.byKey(
          const ValueKey('flashcard_generate_error_banner'),
        );
        await tester.scrollUntilVisible(
          retryBanner,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(retryBanner, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FlashcardReviewView locks 4 ratings before flip, unlocks after 3D flip, and opens PDF ($mode, 360dp, 1.3x)',
      (tester) async {
        FlashcardRating? rated;
        var openedPdf = false;
        var isFlipped = false;

        await _pumpWithTheme(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              return FlashcardReviewView(
                uiState: FlashcardReviewUiState(
                  cards: [sampleCard],
                  currentIndex: 0,
                  isFlipped: isFlipped,
                  courseTitle: 'Java OOP',
                  documentNameById: const {
                    'doc-1': 'Giao_trinh_Java_OOP_PTIT.pdf',
                  },
                ),
                onBack: () {},
                onRetry: () {},
                onFlipCard: () => setState(() => isFlipped = !isFlipped),
                onSubmitRating: (r) => rated = r,
                onOpenSourcePdf: () => openedPdf = true,
              );
            },
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();

        expect(find.text('Encapsulation là gì?'), findsOneWidget);
        expect(find.text('Thẻ 1/1'), findsOneWidget);
        expect(find.text('Lật thẻ để mở khóa đánh giá'), findsOneWidget);

        // Before flip: tapping rating button does nothing
        await tester.tap(find.byKey(const ValueKey('flashcard_rate_good')));
        await tester.pump();
        expect(rated, isNull);

        // Flip card -> 3D flip animation -> back face + source badge + unlocked ratings
        await tester.tap(
          find.byKey(const ValueKey('flashcard_flip_tap_target')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Đáp án'), findsOneWidget);
        expect(find.text('Mức độ ghi nhớ của bạn'), findsOneWidget);
        final sourceBadge = find.byKey(const ValueKey('flashcard_source_badge'));
        expect(sourceBadge, findsOneWidget);
        expectMinTouchTarget(tester, sourceBadge);

        // Verify all 4 rating buttons meet >= 48dp touch target
        for (final key in const [
          'flashcard_rate_again',
          'flashcard_rate_hard',
          'flashcard_rate_good',
          'flashcard_rate_easy',
        ]) {
          expectMinTouchTarget(tester, find.byKey(ValueKey(key)));
        }

        // Verify >= 8dp spacing between adjacent buttons
        final againRect = tester.getRect(
          find.byKey(const ValueKey('flashcard_rate_again')),
        );
        final hardRect = tester.getRect(
          find.byKey(const ValueKey('flashcard_rate_hard')),
        );
        expect(hardRect.left - againRect.right, greaterThanOrEqualTo(8));

        // Tap source badge -> opens PDF callback
        await tester.tap(sourceBadge);
        await tester.pump();
        expect(openedPdf, isTrue);

        // Tap rating button -> now unlocked and fires callback
        await tester.tap(find.byKey(const ValueKey('flashcard_rate_easy')));
        await tester.pump();
        expect(rated, FlashcardRating.easy);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FlashcardSummaryView renders updated SM-2 schedule and action buttons ($mode, 360dp, 1.3x)',
      (tester) async {
        var backToHub = false;
        var backToHome = false;

        final updated = sampleCard.copyWith(
          intervalDays: 4,
          repetitions: 1,
          easeFactor: 2.65,
          nextReviewAt: now.add(const Duration(days: 4)),
        );

        await _pumpWithTheme(
          tester,
          FlashcardSummaryView(
            summary: FlashcardSessionSummary(
              totalReviewed: 1,
              ratingCounts: const {FlashcardRating.easy: 1},
              outcomes: [
                FlashcardReviewOutcome(
                  card: sampleCard,
                  rating: FlashcardRating.easy,
                  updatedCard: updated,
                ),
              ],
              courseTitle: 'Java OOP',
              elapsed: const Duration(seconds: 42),
            ),
            onBackToHub: () => backToHub = true,
            onBackToHome: () => backToHome = true,
          ),
          brightness: brightness,
        );
        await tester.pumpAndSettle();

        expect(find.text('Hoàn thành phiên ôn tập!'), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(find.text('Ôn lại sau 4 ngày'), findsOneWidget);

        final hubBtn = find.byKey(
          const ValueKey('flashcard_summary_hub_button'),
        );
        final homeBtn = find.byKey(
          const ValueKey('flashcard_summary_home_button'),
        );
        expectMinTouchTarget(tester, hubBtn);
        expectMinTouchTarget(tester, homeBtn);

        await tester.tap(hubBtn);
        await tester.tap(homeBtn);
        expect(backToHub, isTrue);
        expect(backToHome, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('FlipFlashcardWidget respects reduced motion (disableAnimations)', (
    tester,
  ) async {
    var flipped = false;
    await _pumpWithTheme(
      tester,
      StatefulBuilder(
        builder: (context, setState) => FlashcardReviewView(
          uiState: FlashcardReviewUiState(
            cards: [sampleCard],
            currentIndex: 0,
            isFlipped: flipped,
            courseTitle: 'Java OOP',
          ),
          onBack: () {},
          onRetry: () {},
          onFlipCard: () => setState(() => flipped = !flipped),
          onSubmitRating: (_) {},
          onOpenSourcePdf: () {},
        ),
      ),
      brightness: Brightness.light,
      disableAnimations: true,
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('flashcard_flip_tap_target')));
    await tester.pump(); // Single pump with zero animation duration
    expect(find.text('Đáp án'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FlashcardReviewView supports flexible switching: prev/next, swipe, deck sheet jump, and shuffle',
    (tester) async {
      final secondCard = sampleCard.copyWith(
        id: 'fc-2',
        front: 'Polymorphism là gì?',
        back: 'Đa hình cho phép gọi phương thức theo đối tượng thực tế.',
      );
      final thirdCard = sampleCard.copyWith(
        id: 'fc-3',
        front: 'Inheritance là gì?',
        back: 'Kế thừa giúp tái sử dụng thuộc tính và phương thức lớp cha.',
      );

      var currentIndex = 0;
      var shuffled = false;

      await _pumpWithTheme(
        tester,
        StatefulBuilder(
          builder: (context, setState) => FlashcardReviewView(
            uiState: FlashcardReviewUiState(
              cards: [sampleCard, secondCard, thirdCard],
              currentIndex: currentIndex,
              isFlipped: false,
              courseTitle: 'Java OOP',
              outcomesByCardId: {
                sampleCard.id: FlashcardReviewOutcome(
                  card: sampleCard,
                  rating: FlashcardRating.good,
                  updatedCard: sampleCard,
                ),
              },
            ),
            onBack: () {},
            onRetry: () {},
            onFlipCard: () {},
            onSubmitRating: (_) {},
            onOpenSourcePdf: () {},
            onPreviousCard: () => setState(() {
              if (currentIndex > 0) currentIndex--;
            }),
            onNextCard: () => setState(() {
              if (currentIndex < 2) currentIndex++;
            }),
            onJumpToCard: (idx) => setState(() => currentIndex = idx),
            onShuffleCards: () => shuffled = true,
          ),
        ),
        brightness: Brightness.light,
      );
      await tester.pumpAndSettle();

      // Verify touch targets >= 48dp for Prev, Next, Shuffle, and Counter Badge
      final prevBtn = find.byKey(const ValueKey('flashcard_prev_button'));
      final nextBtn = find.byKey(const ValueKey('flashcard_next_button'));
      final shuffleBtn = find.byKey(const ValueKey('flashcard_shuffle_button'));
      final counterBadge = find.byKey(const ValueKey('flashcard_counter_badge'));
      expectMinTouchTarget(tester, prevBtn);
      expectMinTouchTarget(tester, nextBtn);
      expectMinTouchTarget(tester, shuffleBtn);
      expectMinTouchTarget(tester, counterBadge);

      // Card 1 shows previous rating pill
      expect(
        find.byKey(const ValueKey('flashcard_previous_rating_pill')),
        findsOneWidget,
      );

      // Tap Next -> moves to card 2
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      expect(find.text('Thẻ 2/3'), findsOneWidget);
      expect(find.text('Polymorphism là gì?'), findsOneWidget);

      // Tap Prev -> back to card 1
      await tester.tap(prevBtn);
      await tester.pumpAndSettle();
      expect(find.text('Thẻ 1/3'), findsOneWidget);

      // Horizontal swipe left -> moves to card 2
      await tester.drag(
        find.byKey(const ValueKey('flashcard_page_view')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thẻ 2/3'), findsOneWidget);

      // Tap counter pill -> opens Deck Jump Sheet -> jump directly to card 3
      await tester.tap(counterBadge);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('flashcard_deck_sheet')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('deck_item_fc-3')));
      await tester.pumpAndSettle();
      expect(find.text('Thẻ 3/3'), findsOneWidget);
      expect(find.text('Inheritance là gì?'), findsOneWidget);

      // Tap Shuffle -> invokes callback
      await tester.tap(shuffleBtn);
      await tester.pump();
      expect(shuffled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
