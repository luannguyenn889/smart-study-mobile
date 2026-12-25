import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../data/quiz_models.dart';
import '../navigation/quiz_routes.dart';
import 'quiz_config_view_model.dart';
import 'quiz_events.dart';
import 'quiz_ui_state.dart';

class QuizHubScreen extends ConsumerStatefulWidget {
  const QuizHubScreen({
    this.initialCourseId,
    this.initialDocumentId,
    this.initialTopic,
    super.key,
  });

  final String? initialCourseId;
  final String? initialDocumentId;
  final String? initialTopic;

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
        oldWidget.initialTopic != widget.initialTopic) {
      if (widget.initialTopic != null &&
          widget.initialTopic!.trim().isNotEmpty) {
        _topicController.text = widget.initialTopic!.trim();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(quizConfigViewModelProvider.notifier).applyInitialParams(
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
        context.push(QuizRoutes.playPath(quiz.id), extra: quiz);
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
    final selection = await showCourseDocumentPickerSheet(
      context,
      courses: uiState.selectableCourses,
      documents: uiState.selectableDocuments,
      initialCourseId: uiState.selectedCourseId,
      initialDocumentIds: uiState.selectedDocumentIds,
      title: 'Chọn môn & tài liệu tạo Quiz',
    );
    if (selection != null && mounted) {
      ref.read(quizConfigViewModelProvider.notifier).updateSelection(selection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(quizConfigViewModelProvider);
    final vm = ref.read(quizConfigViewModelProvider.notifier);

    return QuizHubView(
      uiState: uiState,
      topicController: _topicController,
      onRefresh: vm.refresh,
      onPickCourseAndDocs: () => _openPicker(uiState),
      onNumQuestionsChanged: vm.setNumQuestions,
      onTopicChanged: vm.setTopic,
      onGenerate: vm.generateQuiz,
      onOpenQuiz: vm.openExistingQuiz,
    );
  }
}

class QuizHubView extends StatelessWidget {
  const QuizHubView({
    required this.uiState,
    required this.onRefresh,
    required this.onPickCourseAndDocs,
    required this.onNumQuestionsChanged,
    required this.onTopicChanged,
    required this.onGenerate,
    required this.onOpenQuiz,
    this.topicController,
    super.key,
  });

  final QuizConfigUiState uiState;
  final Future<void> Function() onRefresh;
  final VoidCallback onPickCourseAndDocs;
  final ValueChanged<int> onNumQuestionsChanged;
  final ValueChanged<String> onTopicChanged;
  final VoidCallback onGenerate;
  final ValueChanged<QuizModel> onOpenQuiz;
  final TextEditingController? topicController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SmartStudyTopBar(
        title: 'Luyện tập',
        subtitle: 'Luyện tập trắc nghiệm',
        actions: <Widget>[
          IconButton(
            tooltip: 'Tải lại',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: uiState.isLoadingData ? null : onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: _buildBody(context),
      ),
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
      return ErrorRetryView(
        message: uiState.loadError!,
        onRetry: onRefresh,
      );
    }

    if (uiState.courses.isEmpty) {
      return EmptyStateView(
        icon: Icons.quiz_outlined,
        title: 'Chưa có môn học nào',
        description:
            'Hãy tạo môn học và tải giáo trình PDF đã phân tích (READY) ở tab Thư viện để bắt đầu tạo bài trắc nghiệm.',
        actionLabel: 'Tải lại',
        onAction: onRefresh,
      );
    }

    final viewInsets = MediaQuery.viewInsetsOf(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.listBottomPadding + viewInsets.bottom * 0.2,
        ),
        children: <Widget>[
          _QuizConfigCard(
            uiState: uiState,
            topicController: topicController,
            onPickCourseAndDocs: onPickCourseAndDocs,
            onNumQuestionsChanged: onNumQuestionsChanged,
            onTopicChanged: onTopicChanged,
            onGenerate: onGenerate,
          ),
          const SizedBox(height: AppSpacing.xl),
          _QuizHistorySection(
            quizzes: uiState.quizzes,
            onOpenQuiz: onOpenQuiz,
          ),
        ],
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
    this.topicController,
  });

  final QuizConfigUiState uiState;
  final VoidCallback onPickCourseAndDocs;
  final ValueChanged<int> onNumQuestionsChanged;
  final ValueChanged<String> onTopicChanged;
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
                  padding: const EdgeInsets.all(AppSpacing.md),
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
                  key: ValueKey('quiz_count_chip_$preset'),
                  label: Text('$preset câu'),
                  selected: uiState.numQuestions == preset,
                  onSelected: uiState.isGenerating
                      ? null
                      : (_) => onNumQuestionsChanged(preset),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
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
                      onPressed: uiState.isGenerating ||
                              uiState.numQuestions <= 1
                          ? null
                          : () => onNumQuestionsChanged(uiState.numQuestions - 1),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      child: Text(
                        '${uiState.numQuestions}',
                        key: const ValueKey('quiz_count_value'),
                        style: textTheme.titleMedium?.copyWith(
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
                      onPressed: uiState.isGenerating ||
                              uiState.numQuestions >= 20
                          ? null
                          : () => onNumQuestionsChanged(uiState.numQuestions + 1),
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
              style: textTheme.labelSmall?.copyWith(
                color: semantic.onErrorContainer,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const ValueKey('quiz_topic_field'),
            controller: topicController,
            enabled: !uiState.isGenerating,
            onChanged: onTopicChanged,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Chủ đề (tùy chọn)',
              hintText: 'Ví dụ: Tính đa hình, Deadlock...',
              prefixIcon: const Icon(Icons.topic_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
          ),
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
                        size: AppIconSize.sm,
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

class _QuizHistorySection extends StatelessWidget {
  const _QuizHistorySection({
    required this.quizzes,
    required this.onOpenQuiz,
  });

  final List<QuizModel> quizzes;
  final ValueChanged<QuizModel> onOpenQuiz;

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
        const SizedBox(height: AppSpacing.md),
        if (quizzes.isEmpty)
          SmartStudyCard(
            child: Column(
              children: <Widget>[
                Icon(
                  Icons.history_edu_rounded,
                  size: AppIconSize.lg,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Chưa có bài trắc nghiệm nào',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Tạo bài đầu tiên ở khung phía trên để bắt đầu ôn tập.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          for (final quiz in quizzes) ...<Widget>[
            SmartStudyCard(
              key: ValueKey(quiz.id),
              onTap: () => onOpenQuiz(quiz),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.quiz_rounded,
                      color: colorScheme.primary,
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
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
      ],
    );
  }
}
