import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../data/models/flashcard_models.dart';
import '../navigation/flashcards_routes.dart';
import 'flashcards_events.dart';
import 'flashcards_ui_state.dart';
import 'flashcards_view_model.dart';

/// Màn hình Ôn tập Flashcards với thẻ lật 3D, chuyển thẻ linh hoạt và 4 nút SM-2 (Cụm 07 – TV4).
class FlashcardReviewScreen extends ConsumerStatefulWidget {
  const FlashcardReviewScreen({
    this.courseId,
    this.routeArgs,
    this.onNavigateToPdfReader,
    super.key,
  });

  final String? courseId;
  final FlashcardReviewRouteArgs? routeArgs;
  final OnNavigateToFlashcardPdf? onNavigateToPdfReader;

  @override
  ConsumerState<FlashcardReviewScreen> createState() =>
      _FlashcardReviewScreenState();
}

class _FlashcardReviewScreenState extends ConsumerState<FlashcardReviewScreen> {
  StreamSubscription<FlashcardReviewEvent>? _eventSub;

  @override
  void initState() {
    super.initState();
    final vm = ref.read(flashcardsViewModelProvider.notifier);
    _eventSub = vm.events.listen(_handleEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final args = widget.routeArgs;
      vm.initialize(
        courseId: args?.courseId ?? widget.courseId,
        courseTitle: args?.courseTitle,
        initialCards: args?.cards,
        documentNameById: args?.documentNameById,
      );
    });
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }

  void _handleEvent(FlashcardReviewEvent event) {
    if (!mounted) return;
    switch (event) {
      case NavigateToFlashcardSummary(:final summary):
        context.pushReplacement(FlashcardsRoutes.summary, extra: summary);
      case OpenFlashcardSourcePdf(:final documentId, :final page, :final excerpt):
        final callback = widget.onNavigateToPdfReader;
        if (callback != null) {
          callback(context, documentId, page, excerpt);
        } else {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text('Mở tài liệu nguồn • Trang $page')),
            );
        }
      case ShowFlashcardReviewMessage(:final message, :final isError):
        final colorScheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(milliseconds: 1600),
              content: Text(message),
              backgroundColor: isError ? colorScheme.error : null,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(flashcardsViewModelProvider);
    final vm = ref.read(flashcardsViewModelProvider.notifier);

    return FlashcardReviewView(
      uiState: uiState,
      onBack: () => Navigator.of(context).maybePop(),
      onRetry: () => vm.loadDueCards(courseId: widget.courseId),
      onFlipCard: vm.flipCard,
      onSubmitRating: vm.submitRating,
      onOpenSourcePdf: vm.openCurrentSourcePdf,
      onPreviousCard: vm.goToPrevious,
      onNextCard: vm.goToNext,
      onJumpToCard: vm.jumpToIndex,
      onShuffleCards: vm.shuffleRemainingCards,
    );
  }
}

/// Widget trình bày stateless cho `FlashcardReviewScreen`.
///
/// Tuân thủ `07-flashcards.png`, `design-rule.md` và `ui-ux-pro-max`:
/// - Thẻ lật 3D (`300ms`, `Curves.fastOutSlowIn`, tôn trọng `disableAnimations`).
/// - Chuyển thẻ linh hoạt: vuốt ngang (`PageView`), nút Trước/Sau (`≥ 48dp`),
///   chạm pill `Thẻ X/Y` mở Deck Jump BottomSheet, và nút trộn thẻ chưa ôn.
/// - Chỉ mở khóa 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` sau khi đã lật xem mặt sau.
class FlashcardReviewView extends StatelessWidget {
  const FlashcardReviewView({
    super.key,
    required this.uiState,
    required this.onBack,
    required this.onRetry,
    required this.onFlipCard,
    required this.onSubmitRating,
    required this.onOpenSourcePdf,
    this.onPreviousCard,
    this.onNextCard,
    this.onJumpToCard,
    this.onShuffleCards,
  });

  final FlashcardReviewUiState uiState;
  final VoidCallback onBack;
  final VoidCallback onRetry;
  final VoidCallback onFlipCard;
  final ValueChanged<FlashcardRating> onSubmitRating;
  final VoidCallback onOpenSourcePdf;
  final VoidCallback? onPreviousCard;
  final VoidCallback? onNextCard;
  final ValueChanged<int>? onJumpToCard;
  final VoidCallback? onShuffleCards;

  Future<void> _openDeckJumpSheet(BuildContext context) async {
    if (uiState.cards.isEmpty || onJumpToCard == null) return;
    final selectedIndex = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.78;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: _FlashcardDeckSheet(
            cards: uiState.cards,
            currentIndex: uiState.currentIndex,
            outcomesByCardId: uiState.outcomesByCardId,
            onSelectIndex: (index) => Navigator.of(sheetContext).pop(index),
          ),
        );
      },
    );
    if (selectedIndex != null) {
      onJumpToCard!(selectedIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ReviewHeader(
              title: uiState.courseTitle?.isNotEmpty == true
                  ? 'Flashcards – ${uiState.courseTitle}'
                  : 'Flashcards',
              currentIndex: uiState.currentIndex,
              totalCards: uiState.totalCards,
              progress: uiState.progress,
              canShuffle: uiState.canShuffle && onShuffleCards != null,
              onBack: onBack,
              onShuffle: onShuffleCards,
              onOpenDeckSheet: uiState.totalCards > 0 && onJumpToCard != null
                  ? () => _openDeckJumpSheet(context)
                  : null,
            ),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (uiState.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: LoadingSkeleton(height: 320, borderRadius: AppRadius.xl),
        ),
      );
    }

    if (uiState.errorMessage != null) {
      return ErrorRetryView(
        title: 'Không tải được thẻ ôn tập',
        message: uiState.errorMessage!,
        onRetry: onRetry,
      );
    }

    if (uiState.isEmptyDue || uiState.currentCard == null) {
      return EmptyStateView(
        icon: Icons.task_alt_rounded,
        title: 'Đã ôn xong tất cả thẻ đến hạn!',
        description:
            'Bạn đã hoàn thành toàn bộ thẻ ghi nhớ cần ôn lúc này. Quay lại để tạo thêm bộ thẻ mới.',
        actionLabel: 'Quay lại Flashcards',
        onAction: onBack,
      );
    }

    final card = uiState.currentCard!;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: _SwipeableFlashcardDeck(
            cards: uiState.cards,
            currentIndex: uiState.currentIndex,
            isFlipped: uiState.isFlipped,
            isSubmittingRating: uiState.isSubmittingRating,
            courseTitle: uiState.courseTitle ?? 'Kiến thức trọng tâm',
            documentNameById: uiState.documentNameById,
            outcomesByCardId: uiState.outcomesByCardId,
            onPageChanged: onJumpToCard,
            onTapFlip: onFlipCard,
            onTapSourcePage: onOpenSourcePdf,
          ),
        ),
        if (uiState.totalCards > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: _CardNavigationBar(
              hasPrevious: uiState.hasPrevious && !uiState.isSubmittingRating,
              hasNext: uiState.hasNext && !uiState.isSubmittingRating,
              reviewedCount: uiState.reviewedCount,
              totalCards: uiState.totalCards,
              onPrevious: onPreviousCard,
              onNext: onNextCard,
              onOpenDeckSheet: onJumpToCard != null
                  ? () => _openDeckJumpSheet(context)
                  : null,
            ),
          ),
        if (uiState.submitError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Container(
              key: const ValueKey('flashcard_submit_error_banner'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: semantic.errorContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: AppIconSize.sm,
                      color: semantic.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      uiState.submitError!,
                      style: textTheme.labelSmall?.copyWith(
                        color: semantic.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (!uiState.isFlipped) ...<Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Flexible(
                    child: Text(
                      uiState.isFlipped
                          ? 'Mức độ ghi nhớ của bạn'
                          : 'Lật thẻ để mở khóa đánh giá',
                      key: const ValueKey('flashcard_rating_prompt'),
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: uiState.isFlipped
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                        fontWeight: uiState.isFlipped
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _RatingButtonsBar(
                card: card,
                enabled: uiState.canSubmitRating,
                isSubmitting: uiState.isSubmittingRating,
                onSelectRating: onSubmitRating,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewHeader extends StatelessWidget {
  const _ReviewHeader({
    required this.title,
    required this.currentIndex,
    required this.totalCards,
    required this.progress,
    required this.canShuffle,
    required this.onBack,
    this.onShuffle,
    this.onOpenDeckSheet,
  });

  final String title;
  final int currentIndex;
  final int totalCards;
  final double progress;
  final bool canShuffle;
  final VoidCallback onBack;
  final VoidCallback? onShuffle;
  final VoidCallback? onOpenDeckSheet;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final displayIndex = totalCards == 0
        ? 0
        : (currentIndex + 1).clamp(1, totalCards);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Material(
                color: colorScheme.surface,
                shape: CircleBorder(
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  key: const ValueKey('flashcard_review_back_button'),
                  tooltip: 'Quay lại',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTouchTarget,
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge,
                ),
              ),
              if (totalCards > 1 && onShuffle != null)
                IconButton(
                  key: const ValueKey('flashcard_shuffle_button'),
                  tooltip: 'Trộn thẻ chưa ôn',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTouchTarget,
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  onPressed: canShuffle ? onShuffle : null,
                  icon: const Icon(Icons.shuffle_rounded),
                ),
              if (totalCards > 0)
                Semantics(
                  button: onOpenDeckSheet != null,
                  label:
                      'Thẻ $displayIndex trên $totalCards, chạm để chọn nhanh thẻ bất kỳ',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const ValueKey('flashcard_counter_badge'),
                      onTap: onOpenDeckSheet,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: AppSpacing.minTouchTarget,
                          minHeight: AppSpacing.minTouchTarget,
                        ),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.accentPurpleContainer,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  'Thẻ $displayIndex/$totalCards',
                                  style: textTheme.labelLarge?.copyWith(
                                    color: semantic.onAccentPurpleContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (onOpenDeckSheet != null) ...<Widget>[
                                  const SizedBox(width: 2),
                                  ExcludeSemantics(
                                    child: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: semantic.onAccentPurpleContainer,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (totalCards > 0) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xs),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.fastOutSlowIn,
                  builder: (context, value, _) {
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: semantic.accentPurpleContainer
                          .withValues(alpha: 0.6),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        semantic.onAccentPurpleContainer,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Khung vuốt ngang (`PageView.builder`) đồng bộ 2 chiều giữa thao tác vuốt 1 tay
/// và chuyển thẻ lập trình (nút Trước/Sau, chọn từ Deck Sheet, trộn thẻ, nộp đánh giá).
class _SwipeableFlashcardDeck extends StatefulWidget {
  const _SwipeableFlashcardDeck({
    required this.cards,
    required this.currentIndex,
    required this.isFlipped,
    required this.isSubmittingRating,
    required this.courseTitle,
    required this.documentNameById,
    required this.outcomesByCardId,
    required this.onTapFlip,
    required this.onTapSourcePage,
    this.onPageChanged,
  });

  final List<FlashcardModel> cards;
  final int currentIndex;
  final bool isFlipped;
  final bool isSubmittingRating;
  final String courseTitle;
  final Map<String, String> documentNameById;
  final Map<String, FlashcardReviewOutcome> outcomesByCardId;
  final VoidCallback onTapFlip;
  final VoidCallback onTapSourcePage;
  final ValueChanged<int>? onPageChanged;

  @override
  State<_SwipeableFlashcardDeck> createState() =>
      _SwipeableFlashcardDeckState();
}

class _SwipeableFlashcardDeckState extends State<_SwipeableFlashcardDeck> {
  late final PageController _pageController;
  bool _isAnimatingProgrammatically = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.currentIndex);
  }

  @override
  void didUpdateWidget(covariant _SwipeableFlashcardDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_pageController.hasClients) return;

    final currentPage = _pageController.page?.round();
    final oldMaxIdx = math.max<int>(0, oldWidget.cards.length - 1);
    final newMaxIdx = math.max<int>(0, widget.cards.length - 1);
    final deckOrderChanged =
        oldWidget.cards.length != widget.cards.length ||
        (widget.cards.isNotEmpty &&
            oldWidget.cards.isNotEmpty &&
            oldWidget.cards[oldWidget.currentIndex.clamp(0, oldMaxIdx).toInt()]
                    .id !=
                widget.cards[widget.currentIndex.clamp(0, newMaxIdx).toInt()]
                    .id);

    if (currentPage != widget.currentIndex || deckOrderChanged) {
      final int target = widget.currentIndex.clamp(0, newMaxIdx).toInt();
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      if (disableAnimations ||
          deckOrderChanged && currentPage == target ||
          (currentPage != null && (currentPage - target).abs() > 2)) {
        _pageController.jumpToPage(target);
      } else if (currentPage != target) {
        _isAnimatingProgrammatically = true;
        _pageController
            .animateToPage(
              target,
              duration: const Duration(milliseconds: 240),
              curve: Curves.fastOutSlowIn,
            )
            .whenComplete(() {
              _isAnimatingProgrammatically = false;
            });
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      key: const ValueKey('flashcard_page_view'),
      controller: _pageController,
      physics: widget.isSubmittingRating || widget.cards.length <= 1
          ? const NeverScrollableScrollPhysics()
          : const PageScrollPhysics(),
      itemCount: widget.cards.length,
      onPageChanged: (index) {
        if (_isAnimatingProgrammatically) return;
        if (index != widget.currentIndex) {
          widget.onPageChanged?.call(index);
        }
      },
      itemBuilder: (context, index) {
        final card = widget.cards[index];
        final isActive = index == widget.currentIndex;
        final docName =
            card.sourceDocumentId != null && card.sourceDocumentId!.isNotEmpty
            ? (widget.documentNameById[card.sourceDocumentId!] ??
                  'Tài liệu giáo trình')
            : null;
        final previousOutcome = widget.outcomesByCardId[card.id];

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 520,
                maxHeight: 460,
                minHeight: 240,
              ),
              child: FlipFlashcardWidget(
                key: ValueKey<String>('flip_card_${card.id}'),
                card: card,
                isFlipped: isActive && widget.isFlipped,
                topicLabel: widget.courseTitle,
                sourceDocumentName: docName,
                previousOutcome: previousOutcome,
                onTapFlip: isActive && !widget.isSubmittingRating
                    ? widget.onTapFlip
                    : null,
                onTapSourcePage:
                    isActive &&
                        card.sourceDocumentId != null &&
                        card.sourceDocumentId!.isNotEmpty
                    ? widget.onTapSourcePage
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Thanh điều hướng Trước / Trạng thái phiên / Sau (thay thế đầy đủ cho thao tác vuốt ngang).
class _CardNavigationBar extends StatelessWidget {
  const _CardNavigationBar({
    required this.hasPrevious,
    required this.hasNext,
    required this.reviewedCount,
    required this.totalCards,
    this.onPrevious,
    this.onNext,
    this.onOpenDeckSheet,
  });

  final bool hasPrevious;
  final bool hasNext;
  final int reviewedCount;
  final int totalCards;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onOpenDeckSheet;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        OutlinedButton.icon(
          key: const ValueKey('flashcard_prev_button'),
          onPressed: hasPrevious ? onPrevious : null,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(
              AppSpacing.minTouchTarget,
              AppSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          ),
          icon: const ExcludeSemantics(
            child: Icon(Icons.chevron_left_rounded, size: 20),
          ),
          label: const Text('Trước'),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Center(
            child: TextButton(
              key: const ValueKey('flashcard_deck_progress_button'),
              onPressed: onOpenDeckSheet,
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              ),
              child: Text(
                'Đã ôn $reviewedCount/$totalCards',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        OutlinedButton.icon(
          key: const ValueKey('flashcard_next_button'),
          onPressed: hasNext ? onNext : null,
          iconAlignment: IconAlignment.end,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(
              AppSpacing.minTouchTarget,
              AppSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          ),
          icon: const ExcludeSemantics(
            child: Icon(Icons.chevron_right_rounded, size: 20),
          ),
          label: const Text('Sau'),
        ),
      ],
    );
  }
}

/// BottomSheet danh sách toàn bộ bộ thẻ trong phiên để nhảy nhanh tới bất kỳ thẻ nào.
class _FlashcardDeckSheet extends StatelessWidget {
  const _FlashcardDeckSheet({
    required this.cards,
    required this.currentIndex,
    required this.outcomesByCardId,
    required this.onSelectIndex,
  });

  final List<FlashcardModel> cards;
  final int currentIndex;
  final Map<String, FlashcardReviewOutcome> outcomesByCardId;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return Material(
      key: const ValueKey('flashcard_deck_sheet'),
      color: colorScheme.surface,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xl),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: AppSpacing.md),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Chuyển nhanh thẻ ghi nhớ',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Đã ôn ${outcomesByCardId.length}/${cards.length} thẻ trong phiên',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    constraints: const BoxConstraints(
                      minWidth: AppSpacing.minTouchTarget,
                      minHeight: AppSpacing.minTouchTarget,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colorScheme.outlineVariant),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(AppSpacing.lg),
                itemCount: cards.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  final isCurrent = index == currentIndex;
                  final outcome = outcomesByCardId[card.id];

                  final (badgeBg, badgeFg, badgeIcon, badgeText) =
                      outcome == null
                      ? (
                          colorScheme.surfaceContainerHighest,
                          colorScheme.onSurfaceVariant,
                          Icons.radio_button_unchecked_rounded,
                          'Chưa ôn',
                        )
                      : switch (outcome.rating) {
                          FlashcardRating.again => (
                            semantic.errorContainer,
                            semantic.onErrorContainer,
                            Icons.replay_rounded,
                            outcome.rating.vietnameseLabel,
                          ),
                          FlashcardRating.hard => (
                            semantic.warningContainer,
                            semantic.onWarningContainer,
                            Icons.trending_down_rounded,
                            outcome.rating.vietnameseLabel,
                          ),
                          FlashcardRating.good => (
                            semantic.infoContainer,
                            semantic.onInfoContainer,
                            Icons.thumb_up_alt_outlined,
                            outcome.rating.vietnameseLabel,
                          ),
                          FlashcardRating.easy => (
                            semantic.successContainer,
                            semantic.onSuccessContainer,
                            Icons.bolt_rounded,
                            outcome.rating.vietnameseLabel,
                          ),
                        };

                  return Semantics(
                    button: true,
                    selected: isCurrent,
                    label:
                        'Thẻ ${index + 1}: ${card.front}, trạng thái $badgeText',
                    child: Material(
                      key: ValueKey<String>('deck_item_${card.id}'),
                      color: isCurrent
                          ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                          : colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        side: BorderSide(
                          color: isCurrent
                              ? colorScheme.primary
                              : colorScheme.outlineVariant,
                          width: isCurrent ? 1.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onSelectIndex(index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? colorScheme.primary
                                        : colorScheme.primaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: textTheme.labelLarge?.copyWith(
                                      color: isCurrent
                                          ? colorScheme.onPrimary
                                          : colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Text(
                                    card.front,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodyMedium?.copyWith(
                                      fontWeight: isCurrent
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                    vertical: AppSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.sm,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      ExcludeSemantics(
                                        child: Icon(
                                          badgeIcon,
                                          size: 14,
                                          color: badgeFg,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        badgeText,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: badgeFg,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ Flashcard lật 3D chuẩn `AnimationController` + `Transform` (`Matrix4.rotationY`, `300ms`, `Curves.fastOutSlowIn`).
/// Tự động tắt chuyển động xoay nếu người dùng bật chế độ giảm chuyển động của hệ điều hành.
class FlipFlashcardWidget extends StatefulWidget {
  const FlipFlashcardWidget({
    super.key,
    required this.card,
    required this.isFlipped,
    required this.topicLabel,
    this.sourceDocumentName,
    this.previousOutcome,
    this.onTapFlip,
    this.onTapSourcePage,
  });

  final FlashcardModel card;
  final bool isFlipped;
  final String topicLabel;
  final String? sourceDocumentName;
  final FlashcardReviewOutcome? previousOutcome;
  final VoidCallback? onTapFlip;
  final VoidCallback? onTapSourcePage;

  @override
  State<FlipFlashcardWidget> createState() => _FlipFlashcardWidgetState();
}

class _FlipFlashcardWidgetState extends State<FlipFlashcardWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: widget.isFlipped ? 1.0 : 0.0,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.fastOutSlowIn,
    );
  }

  @override
  void didUpdateWidget(covariant FlipFlashcardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isFlipped != widget.isFlipped) {
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      final target = widget.isFlipped ? 1.0 : 0.0;
      if (disableAnimations) {
        _controller.value = target;
      } else if (widget.isFlipped) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final semanticsLabel = widget.isFlipped
        ? 'Mặt sau đáp án: ${widget.card.back}'
        : 'Mặt trước câu hỏi: ${widget.card.front}';
    final semanticsHint = widget.isFlipped
        ? 'Chạm để lật lại câu hỏi'
        : 'Chạm vào thẻ để lật xem đáp án';

    return Semantics(
      button: true,
      label: semanticsLabel,
      hint: semanticsHint,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final value = _animation.value;
          final showBack = value >= 0.5;
          final angle = disableAnimations ? 0.0 : value * math.pi;

          final face = showBack
              ? _CardBackFace(
                  card: widget.card,
                  sourceDocumentName: widget.sourceDocumentName,
                  onTapFlip: widget.onTapFlip,
                  onTapSourcePage: widget.onTapSourcePage,
                )
              : _CardFrontFace(
                  card: widget.card,
                  topicLabel: widget.topicLabel,
                  previousOutcome: widget.previousOutcome,
                  onTapFlip: widget.onTapFlip,
                );

          if (disableAnimations) {
            return face;
          }

          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle);

          return Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: showBack
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(math.pi),
                    child: face,
                  )
                : face,
          );
        },
      ),
    );
  }
}

class _CardFrontFace extends StatelessWidget {
  const _CardFrontFace({
    required this.card,
    required this.topicLabel,
    this.previousOutcome,
    required this.onTapFlip,
  });

  final FlashcardModel card;
  final String topicLabel;
  final FlashcardReviewOutcome? previousOutcome;
  final VoidCallback? onTapFlip;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return Material(
      key: const ValueKey('flashcard_front_face'),
      color: colorScheme.surface,
      elevation: 1,
      shadowColor: colorScheme.shadow.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('flashcard_flip_tap_target'),
        onTap: onTapFlip,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      topicLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (previousOutcome != null)
                    Container(
                      key: const ValueKey('flashcard_previous_rating_pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.successContainer,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'Đã chọn: ${previousOutcome!.rating.vietnameseLabel}',
                        style: textTheme.labelSmall?.copyWith(
                          color: semantic.onSuccessContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Text(
                      card.front,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineMedium,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      Icons.refresh_rounded,
                      size: AppIconSize.sm,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'Chạm vào thẻ để xem đáp án',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardBackFace extends StatelessWidget {
  const _CardBackFace({
    required this.card,
    this.sourceDocumentName,
    required this.onTapFlip,
    this.onTapSourcePage,
  });

  final FlashcardModel card;
  final String? sourceDocumentName;
  final VoidCallback? onTapFlip;
  final VoidCallback? onTapSourcePage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final hasSource =
        card.sourceDocumentId != null && card.sourceDocumentId!.isNotEmpty;

    return Material(
      key: const ValueKey('flashcard_back_face'),
      color: colorScheme.surface,
      elevation: 1,
      shadowColor: colorScheme.shadow.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('flashcard_flip_tap_target'),
        onTap: onTapFlip,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: semantic.successContainer,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExcludeSemantics(
                        child: Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 16,
                          color: semantic.onSuccessContainer,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Đáp án',
                        style: textTheme.labelLarge?.copyWith(
                          color: semantic.onSuccessContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Text(
                      card.back,
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium?.copyWith(
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              if (hasSource) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Center(
                  child: _SourcePageBadge(
                    documentName: sourceDocumentName ?? 'Tài liệu giáo trình',
                    page: card.sourcePage ?? 1,
                    onTap: onTapSourcePage,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Chạm vào thẻ để quay lại mặt trước',
                textAlign: TextAlign.center,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourcePageBadge extends StatelessWidget {
  const _SourcePageBadge({
    required this.documentName,
    required this.page,
    required this.onTap,
  });

  final String documentName;
  final int page;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'Mở nguồn $documentName, trang $page trong trình đọc PDF',
      child: Material(
        color: colorScheme.primaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.25)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('flashcard_source_badge'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: AppIconSize.sm,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      documentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    ' • Trang $page',
                    maxLines: 1,
                    softWrap: false,
                    style: textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.open_in_new_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RatingButtonsBar extends StatelessWidget {
  const _RatingButtonsBar({
    required this.card,
    required this.enabled,
    required this.isSubmitting,
    required this.onSelectRating,
  });

  final FlashcardModel card;
  final bool enabled;
  final bool isSubmitting;
  final ValueChanged<FlashcardRating> onSelectRating;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget buildButton(FlashcardRating rating) {
      final (bg, fg, icon) = switch (rating) {
        FlashcardRating.again => (
          semantic.errorContainer,
          semantic.onErrorContainer,
          Icons.replay_rounded,
        ),
        FlashcardRating.hard => (
          semantic.warningContainer,
          semantic.onWarningContainer,
          Icons.trending_down_rounded,
        ),
        FlashcardRating.good => (
          semantic.infoContainer,
          semantic.onInfoContainer,
          Icons.thumb_up_alt_outlined,
        ),
        FlashcardRating.easy => (
          semantic.successContainer,
          semantic.onSuccessContainer,
          Icons.bolt_rounded,
        ),
      };

      final intervalHint = card.estimateNextIntervalLabel(rating);

      return _Sm2RatingButton(
        key: ValueKey<String>('flashcard_rate_${rating.apiValue}'),
        label: rating.vietnameseLabel,
        intervalHint: intervalHint,
        icon: icon,
        backgroundColor: bg,
        foregroundColor: fg,
        enabled: enabled,
        onPressed: enabled ? () => onSelectRating(rating) : null,
      );
    }

    return AnimatedOpacity(
      opacity: enabled ? 1.0 : 0.42,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useTwoByTwo = constraints.maxWidth < 400 || textScale > 1.15;

          if (useTwoByTwo) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: buildButton(FlashcardRating.again)),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: buildButton(FlashcardRating.hard)),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: <Widget>[
                    Expanded(child: buildButton(FlashcardRating.good)),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: buildButton(FlashcardRating.easy)),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: <Widget>[
              Expanded(child: buildButton(FlashcardRating.again)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: buildButton(FlashcardRating.hard)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: buildButton(FlashcardRating.good)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: buildButton(FlashcardRating.easy)),
            ],
          );
        },
      ),
    );
  }
}

class _Sm2RatingButton extends StatelessWidget {
  const _Sm2RatingButton({
    super.key,
    required this.label,
    required this.intervalHint,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final String intervalHint;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool enabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      enabled: enabled,
      label: enabled
          ? 'Đánh giá $label, ôn lại sau $intervalHint'
          : 'Đánh giá $label, hãy lật thẻ trước để mở khóa',
      child: Material(
        color: backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
            color: enabled
                ? foregroundColor.withValues(alpha: 0.28)
                : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: 56,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      ExcludeSemantics(
                        child: Icon(
                          icon,
                          size: 16,
                          color: foregroundColor,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: foregroundColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    intervalHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: foregroundColor.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
