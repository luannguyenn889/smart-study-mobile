import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../data/models/flashcard_models.dart';
import '../navigation/flashcards_routes.dart';
import 'flashcards_events.dart';
import 'flashcards_hub_view_model.dart';
import 'flashcards_ui_state.dart';

/// Màn hình Trung tâm Flashcards (Cụm 07 – TV4).
/// Cho phép xem số thẻ cần ôn hôm nay, lọc theo môn, bắt đầu ôn và sinh bộ thẻ mới từ tài liệu READY.
class FlashcardHubScreen extends ConsumerStatefulWidget {
  const FlashcardHubScreen({
    this.initialCourseId,
    this.initialTopic,
    super.key,
  });

  final String? initialCourseId;
  final String? initialTopic;

  @override
  ConsumerState<FlashcardHubScreen> createState() => _FlashcardHubScreenState();
}

class _FlashcardHubScreenState extends ConsumerState<FlashcardHubScreen> {
  StreamSubscription<FlashcardHubEvent>? _eventSub;
  final TextEditingController _topicController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final vm = ref.read(flashcardHubViewModelProvider.notifier);
    _eventSub = vm.events.listen(_handleEvent);
    if (widget.initialTopic != null && widget.initialTopic!.trim().isNotEmpty) {
      _topicController.text = widget.initialTopic!.trim();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      vm.ensureLoaded(
        initialCourseId: widget.initialCourseId,
        initialTopic: widget.initialTopic,
      );
    });
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _topicController.dispose();
    super.dispose();
  }

  void _handleEvent(FlashcardHubEvent event) {
    if (!mounted) return;
    switch (event) {
      case NavigateToFlashcardReview(
        :final cards,
        :final courseId,
        :final courseTitle,
        :final documentNameById,
      ):
        context
            .push<void>(
              FlashcardsRoutes.reviewPath(courseId: courseId),
              extra: FlashcardReviewRouteArgs(
                cards: cards,
                courseId: courseId,
                courseTitle: courseTitle,
                documentNameById: documentNameById,
              ),
            )
            .then((_) {
              if (!mounted) return;
              ref.read(flashcardHubViewModelProvider.notifier).refresh();
            });
      case ShowFlashcardHubMessage(:final message, :final isError):
        final colorScheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: isError ? colorScheme.error : null,
            ),
          );
    }
  }

  Future<void> _openCourseDocumentPicker(FlashcardHubUiState uiState) async {
    final selection = await showCourseDocumentPickerSheet(
      context,
      courses: uiState.selectableCourses,
      documents: uiState.selectableDocuments,
      initialCourseId: uiState.selectedCourseId,
      initialDocumentIds: uiState.selectedDocumentIds,
      title: 'Chọn môn & tài liệu tạo Flashcards',
    );
    if (selection != null && mounted) {
      ref
          .read(flashcardHubViewModelProvider.notifier)
          .updateSelection(selection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(flashcardHubViewModelProvider);
    final vm = ref.read(flashcardHubViewModelProvider.notifier);

    return FlashcardHubView(
      uiState: uiState,
      topicController: _topicController,
      onRefresh: vm.refresh,
      onStartReview: () => vm.startReview(),
      onSelectDueCourseFilter: vm.setDueCourseFilter,
      onOpenPicker: () => _openCourseDocumentPicker(uiState),
      onNumCardsChanged: vm.setNumCards,
      onTopicChanged: vm.setTopic,
      onGenerate: vm.generateFlashcards,
    );
  }
}

/// Widget trình bày stateless cho `FlashcardHubScreen` (hỗ trợ test độc lập Light/Dark/360dp/1.3x).
class FlashcardHubView extends StatelessWidget {
  const FlashcardHubView({
    super.key,
    required this.uiState,
    required this.onRefresh,
    required this.onStartReview,
    required this.onSelectDueCourseFilter,
    required this.onOpenPicker,
    required this.onNumCardsChanged,
    this.onTopicChanged,
    required this.onGenerate,
    this.topicController,
  });

  final FlashcardHubUiState uiState;
  final Future<void> Function() onRefresh;
  final VoidCallback onStartReview;
  final ValueChanged<String?> onSelectDueCourseFilter;
  final VoidCallback onOpenPicker;
  final ValueChanged<int> onNumCardsChanged;
  final ValueChanged<String>? onTopicChanged;
  final VoidCallback onGenerate;
  final TextEditingController? topicController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SmartStudyTopBar(
        title: 'Thẻ ghi nhớ',
        subtitle: 'Ôn tập lặp lại ngắt quãng SM-2',
        actions: <Widget>[
          IconButton(
            tooltip: 'Làm mới',
            onPressed: uiState.isLoading || uiState.isRefreshing
                ? null
                : onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(top: false, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (uiState.isLoading &&
        uiState.courses.isEmpty &&
        uiState.dueCards.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: LoadingSkeletonList(itemCount: 4, itemHeight: 108),
      );
    }

    if (uiState.loadError != null &&
        uiState.courses.isEmpty &&
        uiState.dueCards.isEmpty) {
      return ErrorRetryView(
        title: 'Không thể tải Flashcards',
        message: uiState.loadError!,
        onRetry: onRefresh,
      );
    }

    if (uiState.courses.isEmpty && uiState.dueCards.isEmpty) {
      return EmptyStateView(
        icon: Icons.style_outlined,
        title: 'Chưa có môn học nào',
        description:
            'Hãy tạo môn học và tải lên tài liệu PDF đã phân tích (READY) tại Thư viện để tạo bộ thẻ ghi nhớ.',
        actionLabel: 'Tải lại',
        onAction: onRefresh,
      );
    }

    final filteredDue = uiState.filteredDueCards;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        key: const PageStorageKey<String>('flashcard_hub_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.listBottomPadding + viewInsets.bottom * 0.2,
        ),
        children: <Widget>[
          if (uiState.loadError != null) ...<Widget>[
            _InlineErrorNotice(
              message: uiState.loadError!,
              onRetry: onRefresh,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          _DueTodayHeroCard(
            totalDue: uiState.dueCards.length,
            filteredDueCount: filteredDue.length,
            courses: uiState.courses,
            selectedFilterCourseId: uiState.dueCourseFilterId,
            dueCountForCourse: uiState.dueCountForCourse,
            onSelectCourseFilter: onSelectDueCourseFilter,
            onStartReview: onStartReview,
          ),
          const SizedBox(height: AppSpacing.xl),
          _GenerateFlashcardsCard(
            uiState: uiState,
            topicController: topicController,
            onOpenPicker: onOpenPicker,
            onNumCardsChanged: onNumCardsChanged,
            onTopicChanged: onTopicChanged,
            onGenerate: onGenerate,
          ),
          if (filteredDue.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            _DuePreviewSection(
              cards: filteredDue,
              courseNameFor: uiState.courseNameFor,
              documentNameFor: uiState.documentNameFor,
              onStartReview: onStartReview,
            ),
          ],
        ],
      ),
    );
  }
}

class _DueTodayHeroCard extends StatelessWidget {
  const _DueTodayHeroCard({
    required this.totalDue,
    required this.filteredDueCount,
    required this.courses,
    required this.selectedFilterCourseId,
    required this.dueCountForCourse,
    required this.onSelectCourseFilter,
    required this.onStartReview,
  });

  final int totalDue;
  final int filteredDueCount;
  final List<dynamic> courses;
  final String? selectedFilterCourseId;
  final int Function(String courseId) dueCountForCourse;
  final ValueChanged<String?> onSelectCourseFilter;
  final VoidCallback onStartReview;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final hasDue = filteredDueCount > 0;

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: hasDue
                        ? semantic.accentPurpleContainer
                        : semantic.successContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(
                    hasDue
                        ? Icons.style_rounded
                        : Icons.check_circle_outline_rounded,
                    size: AppIconSize.md,
                    color: hasDue
                        ? semantic.onAccentPurpleContainer
                        : semantic.onSuccessContainer,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      hasDue
                          ? '$filteredDueCount thẻ cần ôn hôm nay'
                          : 'Bạn đã ôn xong thẻ đến hạn',
                      key: const ValueKey('flashcard_hub_due_title'),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      hasDue
                          ? 'Ôn tập đều đặn theo thuật toán SM-2 để ghi nhớ lâu dài.'
                          : 'Tạo thêm bộ thẻ mới từ tài liệu READY bên dưới để luyện tập tiếp.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (totalDue > 0 && courses.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: FilterChip(
                      key: const ValueKey('flashcard_due_filter_all'),
                      label: Text('Tất cả ($totalDue)'),
                      selected: selectedFilterCourseId == null,
                      onSelected: (_) => onSelectCourseFilter(null),
                    ),
                  ),
                  for (final course in courses)
                    if (dueCountForCourse(course.id as String) > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          key: ValueKey('flashcard_due_filter_${course.id}'),
                          label: Text(
                            '${course.name} (${dueCountForCourse(course.id as String)})',
                          ),
                          selected: selectedFilterCourseId == course.id,
                          onSelected: (_) =>
                              onSelectCourseFilter(course.id as String),
                        ),
                      ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            key: const ValueKey('flashcard_start_review_button'),
            label: hasDue
                ? 'Bắt đầu ôn ngay ($filteredDueCount thẻ)'
                : 'Chưa có thẻ đến hạn',
            icon: Icons.play_arrow_rounded,
            onPressed: hasDue ? onStartReview : null,
          ),
        ],
      ),
    );
  }
}

class _GenerateFlashcardsCard extends StatelessWidget {
  const _GenerateFlashcardsCard({
    required this.uiState,
    required this.onOpenPicker,
    required this.onNumCardsChanged,
    this.onTopicChanged,
    required this.onGenerate,
    this.topicController,
  });

  final FlashcardHubUiState uiState;
  final VoidCallback onOpenPicker;
  final ValueChanged<int> onNumCardsChanged;
  final ValueChanged<String>? onTopicChanged;
  final VoidCallback onGenerate;
  final TextEditingController? topicController;

  static const List<int> _presets = <int>[5, 10, 15];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final selectedCourse = uiState.selectedCourse;
    final readyCount = uiState.readyDocumentsForSelectedCourse.length;
    final selectedNames = uiState.selectedDocumentNames;

    final docSummary = readyCount == 0
        ? 'Chưa có tài liệu READY trong môn này'
        : (selectedNames.isEmpty
              ? 'Tất cả $readyCount tài liệu đã phân tích (READY)'
              : '${selectedNames.length} tài liệu đã chọn');

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: AppIconSize.md,
                    color: colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Tạo bộ thẻ mới bằng AI',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Chọn môn học, tài liệu READY và số lượng thẻ (1–20)',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            button: true,
            label:
                'Chọn môn học và tài liệu. Đang chọn ${selectedCourse?.name ?? 'chưa chọn'}, $docSummary',
            child: Material(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('flashcard_picker_button'),
                onTap: uiState.isGenerating ? null : onOpenPicker,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    child: Row(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            Icons.menu_book_rounded,
                            size: AppIconSize.md,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                selectedCourse?.name ?? 'Chọn môn học',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                docSummary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: readyCount == 0
                                      ? semantic.onWarningContainer
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        ExcludeSemantics(
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Số lượng thẻ (1–20)',
            style: textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final preset in _presets)
                ChoiceChip(
                  key: ValueKey('flashcard_preset_$preset'),
                  label: Text('$preset thẻ'),
                  selected: uiState.numCards == preset,
                  onSelected: uiState.isGenerating
                      ? null
                      : (_) => onNumCardsChanged(preset),
                ),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      key: const ValueKey('flashcard_count_decrement'),
                      tooltip: 'Giảm số thẻ',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed: uiState.isGenerating || uiState.numCards <= 1
                          ? null
                          : () => onNumCardsChanged(uiState.numCards - 1),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      child: Text(
                        '${uiState.numCards}',
                        key: const ValueKey('flashcard_count_value'),
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('flashcard_count_increment'),
                      tooltip: 'Tăng số thẻ',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed: uiState.isGenerating || uiState.numCards >= 20
                          ? null
                          : () => onNumCardsChanged(uiState.numCards + 1),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (uiState.numCardsError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              uiState.numCardsError!,
              key: const ValueKey('flashcard_num_cards_error'),
              style: textTheme.labelSmall?.copyWith(color: colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const ValueKey('flashcard_topic_field'),
            controller: topicController,
            enabled: !uiState.isGenerating,
            textInputAction: TextInputAction.done,
            maxLength: 200,
            onChanged: onTopicChanged,
            decoration: InputDecoration(
              labelText: 'Chủ đề tập trung (tùy chọn)',
              hintText: 'VD: Đa hình, Đóng gói, Chương 3...',
              helperText: uiState.topic.trim().isEmpty
                  ? 'Để trống để AI tạo thẻ ngẫu nhiên trên toàn tài liệu.'
                  : 'AI sẽ tập trung tạo thẻ xoay quanh chủ đề này.',
              helperMaxLines: 2,
              counterText: '',
              prefixIcon: const Icon(Icons.topic_outlined),
              suffixIcon: uiState.topic.trim().isNotEmpty
                  ? IconButton(
                      key: const ValueKey('flashcard_topic_clear_button'),
                      tooltip: 'Xóa chủ đề',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed: uiState.isGenerating
                          ? null
                          : () {
                              topicController?.clear();
                              onTopicChanged?.call('');
                            },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
          if (uiState.isGenerating) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _GeneratingFlashcardsBanner(numCards: uiState.numCards),
          ],
          if (uiState.generateError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _InlineErrorNotice(
              key: const ValueKey('flashcard_generate_error_banner'),
              message: uiState.generateError!,
              onRetry: uiState.isGenerating ? null : onGenerate,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            key: const ValueKey('flashcard_generate_button'),
            label: uiState.isGenerating
                ? 'Đang tạo thẻ ghi nhớ...'
                : 'Tạo thẻ ghi nhớ',
            icon: Icons.auto_awesome_rounded,
            isLoading: uiState.isGenerating,
            onPressed: uiState.canGenerate ? onGenerate : null,
          ),
        ],
      ),
    );
  }
}

class _GeneratingFlashcardsBanner extends StatelessWidget {
  const _GeneratingFlashcardsBanner({required this.numCards});

  final int numCards;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const ValueKey('flashcard_generating_banner'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: AppIconSize.md,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'AI đang tổng hợp $numCards thẻ ghi nhớ từ giáo trình...',
                  style: textTheme.labelLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: const LinearProgressIndicator(minHeight: 6),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Quá trình này có thể mất vài giây tùy độ dài tài liệu.',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuePreviewSection extends StatelessWidget {
  const _DuePreviewSection({
    required this.cards,
    required this.courseNameFor,
    required this.documentNameFor,
    required this.onStartReview,
  });

  final List<FlashcardModel> cards;
  final String Function(String courseId) courseNameFor;
  final String? Function(String? docId) documentNameFor;
  final VoidCallback onStartReview;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final previewCards = cards.take(5).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Thẻ đến hạn (${cards.length})',
                style: textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: onStartReview,
              child: const Text('Ôn tất cả'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (var i = 0; i < previewCards.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          SmartStudyCard(
            key: ValueKey<String>(previewCards[i].id),
            onTap: onStartReview,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.accentPurpleContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        courseNameFor(previewCards[i].courseId),
                        style: textTheme.labelSmall?.copyWith(
                          color: semantic.onAccentPurpleContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (previewCards[i].sourcePage != null)
                      Text(
                        '${documentNameFor(previewCards[i].sourceDocumentId) ?? 'Giáo trình'} • Trang ${previewCards[i].sourcePage}',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  previewCards[i].front,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _InlineErrorNotice extends StatelessWidget {
  const _InlineErrorNotice({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: semantic.errorContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  Icons.error_outline_rounded,
                  size: AppIconSize.md,
                  color: semantic.onErrorContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(
                    color: semantic.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('flashcard_generate_retry_button'),
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: semantic.onErrorContainer,
                  minimumSize: const Size(
                    AppSpacing.minTouchTarget,
                    AppSpacing.minTouchTarget,
                  ),
                ),
                child: const Text('Thử lại'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
