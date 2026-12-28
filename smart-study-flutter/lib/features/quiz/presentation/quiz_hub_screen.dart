import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../../courses/data/course_model.dart';
import '../../flashcards/navigation/flashcards_routes.dart';
import '../data/quiz_models.dart';
import '../navigation/quiz_routes.dart';
import 'quiz_config_view_model.dart';
import 'quiz_events.dart';
import 'quiz_ui_state.dart';

Color _resolveCourseColor(String? hex, Color fallback) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length != 6 && cleaned.length != 8) return fallback;
  final parsed = int.tryParse(cleaned, radix: 16);
  if (parsed == null) return fallback;
  if (cleaned.length == 6) {
    return Color.fromARGB(
      255,
      (parsed >> 16) & 255,
      (parsed >> 8) & 255,
      parsed & 255,
    );
  }
  return Color(parsed);
}

class QuizHubScreen extends ConsumerStatefulWidget {
  const QuizHubScreen({
    this.initialCourseId,
    this.initialDocumentId,
    this.initialTopic,
    this.initialPage,
    super.key,
  });

  final String? initialCourseId;
  final String? initialDocumentId;
  final String? initialTopic;
  final int? initialPage;

  @override
  ConsumerState<QuizHubScreen> createState() => _QuizHubScreenState();
}

class _QuizHubScreenState extends ConsumerState<QuizHubScreen> {
  StreamSubscription<QuizConfigEvent>? _eventSubscription;
  final TextEditingController _topicController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final vm = ref.read(quizConfigViewModelProvider.notifier);
    _eventSubscription = vm.events.listen(_handleEvent);
    if (widget.initialTopic != null && widget.initialTopic!.trim().isNotEmpty) {
      _topicController.text = widget.initialTopic!.trim();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      vm.ensureLoaded(
        initialCourseId: widget.initialCourseId,
        initialDocumentId: widget.initialDocumentId,
        initialTopic: widget.initialTopic,
      );
    });
  }

  @override
  void didUpdateWidget(covariant QuizHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCourseId != widget.initialCourseId ||
        oldWidget.initialDocumentId != widget.initialDocumentId ||
        oldWidget.initialTopic != widget.initialTopic ||
        oldWidget.initialPage != widget.initialPage) {
      if (widget.initialTopic != null &&
          widget.initialTopic!.trim().isNotEmpty) {
        _topicController.text = widget.initialTopic!.trim();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(quizConfigViewModelProvider.notifier)
            .applyInitialParams(
              courseId: widget.initialCourseId,
              documentId: widget.initialDocumentId,
              topic: widget.initialTopic,
            );
      });
    }
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    _topicController.dispose();
    super.dispose();
  }

  void _handleEvent(QuizConfigEvent event) {
    if (!mounted) return;
    switch (event) {
      case NavigateToQuizPlay(:final quiz):
        context.push(QuizRoutes.playPath(quiz.id), extra: quiz).then((_) {
          if (!mounted) return;
          ref.read(quizConfigViewModelProvider.notifier).refresh();
        });
      case ShowQuizConfigMessage(:final message, :final isError):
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

  Future<void> _openPicker(QuizConfigUiState uiState) async {
    final vm = ref.read(quizConfigViewModelProvider.notifier);
    final selection = await showCourseDocumentPickerSheet(
      context,
      courses: uiState.selectableCourses,
      documents: uiState.selectableDocuments,
      initialCourseId: uiState.selectedCourseId,
      initialDocumentIds: uiState.selectedDocumentIds,
      reindexingDocumentIds: uiState.reindexingDocumentIds,
      onReindexDocument: vm.reindexDocument,
      title: 'Chọn môn & tài liệu tạo Quiz',
    );
    if (selection != null && mounted) {
      vm.updateSelection(selection);
    }
  }

  Future<void> _confirmDeleteQuiz(QuizModel quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Xóa bài trắc nghiệm?'),
          content: Text(
            'Bạn có chắc muốn xóa "${quiz.title}"? Toàn bộ câu hỏi và lịch sử điểm của bài này sẽ bị xóa vĩnh viễn.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Giữ lại'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Xóa bài trắc nghiệm'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await ref.read(quizConfigViewModelProvider.notifier).deleteQuiz(quiz);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(quizConfigViewModelProvider);
    final vm = ref.read(quizConfigViewModelProvider.notifier);

    return QuizHubView(
      uiState: uiState,
      readerPage: widget.initialPage,
      topicController: _topicController,
      onRefresh: vm.refresh,
      onPickCourseAndDocs: () => _openPicker(uiState),
      onNumQuestionsChanged: vm.setNumQuestions,
      onTopicChanged: vm.setTopic,
      onDifficultyChanged: vm.setDifficulty,
      onGenerate: vm.generateQuiz,
      onHistoryCourseFilterChanged: vm.setHistoryCourseFilter,
      onOpenQuiz: vm.openExistingQuiz,
      onDeleteQuiz: _confirmDeleteQuiz,
      onOpenFlashcards: () => context.push(
        FlashcardsRoutes.hubPath(courseId: uiState.selectedCourseId),
      ),
    );
  }
}

class QuizHubView extends StatelessWidget {
  const QuizHubView({
    required this.uiState,
    this.readerPage,
    required this.onRefresh,
    required this.onPickCourseAndDocs,
    required this.onNumQuestionsChanged,
    required this.onTopicChanged,
    required this.onGenerate,
    required this.onOpenQuiz,
    this.onDifficultyChanged,
    this.onHistoryCourseFilterChanged,
    this.onDeleteQuiz,
    this.onOpenFlashcards,
    this.topicController,
    super.key,
  });

  final QuizConfigUiState uiState;
  final int? readerPage;
  final Future<void> Function() onRefresh;
  final VoidCallback onPickCourseAndDocs;
  final ValueChanged<int> onNumQuestionsChanged;
  final ValueChanged<String> onTopicChanged;
  final ValueChanged<QuizDifficulty>? onDifficultyChanged;
  final VoidCallback onGenerate;
  final ValueChanged<String?>? onHistoryCourseFilterChanged;
  final ValueChanged<QuizModel> onOpenQuiz;
  final ValueChanged<QuizModel>? onDeleteQuiz;
  final VoidCallback? onOpenFlashcards;
  final TextEditingController? topicController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SmartStudyTopBar(
        title: 'Luyện tập',
        subtitle: readerPage == null
            ? 'Luyện tập trắc nghiệm'
            : 'Nguồn từ tài liệu • Trang $readerPage',
        actions: <Widget>[
          if (onOpenFlashcards != null)
            IconButton(
              key: const ValueKey('quiz_open_flashcards_button'),
              tooltip: 'Thẻ ghi nhớ (Flashcards)',
              onPressed: onOpenFlashcards,
              icon: const Icon(Icons.style_rounded),
            ),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: uiState.isLoadingData ? null : onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(top: false, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (uiState.isLoadingData &&
        uiState.courses.isEmpty &&
        uiState.quizzes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: LoadingSkeletonList(itemCount: 4, itemHeight: 112),
      );
    }

    if (uiState.loadError != null && uiState.courses.isEmpty) {
      return ErrorRetryView(message: uiState.loadError!, onRetry: onRefresh);
    }

    if (uiState.courses.isEmpty) {
      return EmptyStateView(
        icon: Icons.quiz_outlined,
        title: 'Chưa có môn học nào',
        description: 'Hãy tạo môn học và tải giáo trình PDF đã phân tích (READY) ở tab Thư viện để bắt đầu tạo bài trắc nghiệm.',
        actionLabel: 'Tải lại',
        onAction: onRefresh,
      );
    }

    final viewInsets = MediaQuery.viewInsetsOf(context);
    final filteredQuizzes = uiState.filteredQuizzes;
    final hasHistoryItems = filteredQuizzes.isNotEmpty;
    final itemCount = 2 + (hasHistoryItems ? filteredQuizzes.length : 1);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.listBottomPadding + viewInsets.bottom * 0.2,
        ),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              child: _QuizConfigCard(
                uiState: uiState,
                topicController: topicController,
                onPickCourseAndDocs: onPickCourseAndDocs,
                onNumQuestionsChanged: onNumQuestionsChanged,
                onTopicChanged: onTopicChanged,
                onDifficultyChanged: onDifficultyChanged,
                onGenerate: onGenerate,
              ),
            );
          }

          if (index == 1) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _QuizHistoryHeader(
                courses: uiState.courses,
                selectedFilterCourseId: uiState.historyCourseFilterId,
                onFilterChanged: onHistoryCourseFilterChanged,
              ),
            );
          }

          if (!hasHistoryItems) {
            return _EmptyHistoryCard(
              isFiltered: uiState.historyCourseFilterId != null,
            );
          }

          final quiz = filteredQuizzes[index - 2];
          final course = uiState.courseById(quiz.courseId);
          final isDeleting = uiState.deletingQuizIds.contains(quiz.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _QuizHistoryItemCard(
              key: ValueKey(quiz.id),
              quiz: quiz,
              course: course,
              isDeleting: isDeleting,
              onOpen: () => onOpenQuiz(quiz),
              onDelete: onDeleteQuiz == null ? null : () => onDeleteQuiz!(quiz),
            ),
          );
        },
      ),
    );
  }
}

class _QuizConfigCard extends StatelessWidget {
  const _QuizConfigCard({
    required this.uiState,
    required this.onPickCourseAndDocs,
    required this.onNumQuestionsChanged,
    required this.onTopicChanged,
    required this.onGenerate,
    this.onDifficultyChanged,
    this.topicController,
  });

  final QuizConfigUiState uiState;
  final VoidCallback onPickCourseAndDocs;
  final ValueChanged<int> onNumQuestionsChanged;
  final ValueChanged<String> onTopicChanged;
  final ValueChanged<QuizDifficulty>? onDifficultyChanged;
  final VoidCallback onGenerate;
  final TextEditingController? topicController;

  static const List<int> _presetCounts = <int>[5, 10, 15];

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
              ? 'Tất cả $readyCount tài liệu READY'
              : '${selectedNames.length} tài liệu đã chọn');

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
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
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Tạo bài trắc nghiệm mới',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Chọn môn học, tài liệu READY và số câu hỏi',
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
          Material(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('quiz_picker_button'),
              onTap: uiState.isGenerating ? null : onPickCourseAndDocs,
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
                      Icon(
                        Icons.menu_book_rounded,
                        size: AppIconSize.md,
                        color: colorScheme.primary,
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
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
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
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Số câu hỏi (1–20)',
            style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final preset in _presetCounts)
                ChoiceChip(
                  label: Text('$preset câu'),
                  selected: uiState.numQuestions == preset,
                  onSelected: uiState.isGenerating
                      ? null
                      : (_) => onNumQuestionsChanged(preset),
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
                      key: const ValueKey('quiz_count_decrement'),
                      tooltip: 'Giảm số câu',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed:
                          uiState.isGenerating || uiState.numQuestions <= 1
                          ? null
                          : () =>
                                onNumQuestionsChanged(uiState.numQuestions - 1),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      child: Text(
                        '${uiState.numQuestions}',
                        key: const ValueKey('quiz_count_value'),
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('quiz_count_increment'),
                      tooltip: 'Tăng số câu',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed:
                          uiState.isGenerating || uiState.numQuestions >= 20
                          ? null
                          : () =>
                                onNumQuestionsChanged(uiState.numQuestions + 1),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (uiState.numQuestionsError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              uiState.numQuestionsError!,
              style: textTheme.labelSmall?.copyWith(color: colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Mức độ câu hỏi',
            style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final diff in QuizDifficulty.values)
                ChoiceChip(
                  key: ValueKey('quiz_difficulty_${diff.apiValue}'),
                  label: Text(diff.label),
                  selected: uiState.difficulty == diff,
                  onSelected:
                      uiState.isGenerating || onDifficultyChanged == null
                      ? null
                      : (_) => onDifficultyChanged!(diff),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const ValueKey('quiz_topic_field'),
            controller: topicController,
            enabled: !uiState.isGenerating,
            onChanged: onTopicChanged,
            decoration: const InputDecoration(
              labelText: 'Chủ đề (tùy chọn)',
              hintText: 'VD: Chương 3, Cây nhị phân, Con trỏ...',
              prefixIcon: Icon(Icons.topic_outlined),
            ),
          ),
          if (uiState.isGenerating) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _GeneratingProgressCard(numQuestions: uiState.numQuestions),
          ],
          if (uiState.generateError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Container(
              key: const ValueKey('quiz_generate_error_banner'),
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
                      Icon(
                        Icons.error_outline_rounded,
                        size: AppIconSize.md,
                        color: semantic.onErrorContainer,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          uiState.generateError!,
                          style: textTheme.bodyMedium?.copyWith(
                            color: semantic.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const ValueKey('quiz_generate_retry_button'),
                      onPressed: uiState.isGenerating ? null : onGenerate,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(
                          AppSpacing.minTouchTarget,
                          AppSpacing.minTouchTarget,
                        ),
                        foregroundColor: semantic.onErrorContainer,
                      ),
                      child: const Text('Thử lại'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            key: const ValueKey('quiz_generate_button'),
            label: uiState.isGenerating
                ? 'Đang tạo câu hỏi...'
                : 'Tạo bài trắc nghiệm',
            icon: Icons.play_arrow_rounded,
            isLoading: uiState.isGenerating,
            onPressed: uiState.canGenerate ? onGenerate : null,
          ),
        ],
      ),
    );
  }
}

class _GeneratingProgressCard extends StatelessWidget {
  const _GeneratingProgressCard({required this.numQuestions});

  final int numQuestions;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const ValueKey('quiz_generating_progress_card'),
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
              Icon(
                Icons.auto_awesome_rounded,
                size: AppIconSize.md,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Đang trích xuất kiến thức & biên soạn $numQuestions câu hỏi...',
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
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
            'Quá trình này có thể mất 10–25 giây với bộ câu hỏi dài.',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizHistoryHeader extends StatelessWidget {
  const _QuizHistoryHeader({
    required this.courses,
    required this.selectedFilterCourseId,
    required this.onFilterChanged,
  });

  final List<CourseModel> courses;
  final String? selectedFilterCourseId;
  final ValueChanged<String?>? onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Bài trắc nghiệm đã tạo',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (courses.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: FilterChip(
                    key: const ValueKey('quiz_history_filter_all'),
                    label: const Text('Tất cả'),
                    selected: selectedFilterCourseId == null,
                    onSelected: onFilterChanged == null
                        ? null
                        : (_) => onFilterChanged!(null),
                  ),
                ),
                for (final course in courses)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: FilterChip(
                      key: ValueKey('quiz_history_filter_${course.id}'),
                      avatar: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _resolveCourseColor(
                            course.colorHex,
                            colorScheme.primary,
                          ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(course.name),
                      selected: selectedFilterCourseId == course.id,
                      onSelected: onFilterChanged == null
                          ? null
                          : (_) => onFilterChanged!(
                              selectedFilterCourseId == course.id
                                  ? null
                                  : course.id,
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyHistoryCard extends StatelessWidget {
  const _EmptyHistoryCard({required this.isFiltered});

  final bool isFiltered;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return SmartStudyCard(
      child: Column(
        children: <Widget>[
          Icon(
            Icons.history_edu_rounded,
            size: AppIconSize.lg,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isFiltered
                ? 'Chưa có bài trắc nghiệm cho môn này'
                : 'Chưa có bài trắc nghiệm nào',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isFiltered
                ? 'Chọn môn khác hoặc tạo bài mới ở khung phía trên.'
                : 'Tạo bài đầu tiên ở khung phía trên để bắt đầu ôn tập.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizHistoryItemCard extends StatelessWidget {
  const _QuizHistoryItemCard({
    required this.quiz,
    required this.course,
    required this.isDeleting,
    required this.onOpen,
    this.onDelete,
    super.key,
  });

  final QuizModel quiz;
  final CourseModel? course;
  final bool isDeleting;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final semantic = SmartStudySemanticColors.of(context);
    final accentColor = _resolveCourseColor(
      course?.colorHex,
      colorScheme.primary,
    );

    final scoreLabel = quiz.attemptCount > 0
        ? '${(quiz.latestScore ?? quiz.bestScore ?? 0).round()}% • ${quiz.attemptCount} lần làm'
        : 'Chưa làm';

    return SmartStudyCard(
      onTap: isDeleting ? null : onOpen,
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              Icons.quiz_rounded,
              color: accentColor,
              size: AppIconSize.md,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  quiz.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (course != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          course!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: accentColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Text(
                      '${quiz.questions.length} câu hỏi'
                      '${quiz.topic != null && quiz.topic!.isNotEmpty ? ' • ${quiz.topic}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  scoreLabel,
                  style: textTheme.labelSmall?.copyWith(
                    color: quiz.attemptCount > 0
                        ? semantic.onSuccessContainer
                        : colorScheme.onSurfaceVariant,
                    fontWeight: quiz.attemptCount > 0
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              key: ValueKey('delete_quiz_${quiz.id}'),
              tooltip: 'Xóa bài trắc nghiệm',
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              onPressed: isDeleting ? null : onDelete,
              icon: isDeleting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.error,
                      ),
                    )
                  : Icon(
                      Icons.delete_outline_rounded,
                      size: AppIconSize.md,
                      color: colorScheme.onSurfaceVariant,
                    ),
            )
          else ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
  }
}
