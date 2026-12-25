import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../data/quiz_models.dart';
import '../navigation/quiz_routes.dart';
import 'quiz_events.dart';
import 'quiz_play_view_model.dart';
import 'quiz_ui_state.dart';

class QuizPlayScreen extends ConsumerStatefulWidget {
  const QuizPlayScreen({
    required this.quizId,
    this.initialQuiz,
    super.key,
  });

  final String quizId;
  final QuizModel? initialQuiz;

  @override
  ConsumerState<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _QuizPlayScreenState extends ConsumerState<QuizPlayScreen> {
  StreamSubscription<QuizPlayEvent>? _eventSubscription;

  @override
  void initState() {
    super.initState();
    final vm = ref.read(quizPlayViewModelProvider(widget.quizId).notifier);
    _eventSubscription = vm.events.listen(_handleEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      vm.initialize(initialQuiz: widget.initialQuiz);
    });
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    super.dispose();
  }

  void _handleEvent(QuizPlayEvent event) {
    if (!mounted) return;
    switch (event) {
      case NavigateToQuizResult(:final args):
        context.pushReplacement(
          QuizRoutes.resultPath(args.quiz.id),
          extra: args,
        );
      case ShowQuizPlayMessage(:final message, :final isError):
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

  Future<void> _confirmSubmit(QuizPlayUiState uiState) async {
    final vm = ref.read(quizPlayViewModelProvider(widget.quizId).notifier);
    if (!uiState.allAnswered) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Nộp bài sớm?'),
          content: Text(
            'Bạn còn ${uiState.unansweredCount} câu chưa trả lời. '
            'Các câu bỏ trống sẽ được tính là chưa đúng.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
              ),
              child: const Text('Làm tiếp'),
            ),
            FilledButton(
              key: const ValueKey('quiz_confirm_submit_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
              ),
              child: const Text('Nộp bài'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await vm.submit();
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(quizPlayViewModelProvider(widget.quizId));
    final vm = ref.read(quizPlayViewModelProvider(widget.quizId).notifier);

    return QuizPlayView(
      uiState: uiState,
      onRetryLoad: vm.reload,
      onSelectOption: vm.selectOption,
      onPrevious: vm.previousQuestion,
      onNext: vm.nextQuestion,
      onSubmit: () => _confirmSubmit(uiState),
    );
  }
}

class QuizPlayView extends StatelessWidget {
  const QuizPlayView({
    required this.uiState,
    required this.onRetryLoad,
    required this.onSelectOption,
    required this.onPrevious,
    required this.onNext,
    required this.onSubmit,
    super.key,
  });

  final QuizPlayUiState uiState;
  final VoidCallback onRetryLoad;
  final ValueChanged<int> onSelectOption;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSubmit;

  static const List<String> _optionLabels = <String>['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final question = uiState.currentQuestion;

    return Scaffold(
      appBar: SmartStudyTopBar(
        title: uiState.quiz?.title ?? 'Làm bài trắc nghiệm',
        subtitle: uiState.totalQuestions > 0
            ? 'Câu ${uiState.currentIndex + 1} / ${uiState.totalQuestions}'
            : null,
        actions: <Widget>[
          if (uiState.totalQuestions > 0)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: AppSpacing.xs + 2,
                  ),
                  decoration: BoxDecoration(
                    color: semantic.warningContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.timer_outlined,
                        size: AppIconSize.sm,
                        color: semantic.onWarningContainer,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        formatQuizDuration(uiState.elapsedSeconds),
                        key: const ValueKey('quiz_timer_text'),
                        style: textTheme.labelSmall?.copyWith(
                          color: semantic.onWarningContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(
          context,
          colorScheme,
          textTheme,
          semantic,
          disableAnimations,
          question,
        ),
      ),
      bottomNavigationBar: question == null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('quiz_prev_button'),
                        onPressed:
                            uiState.isFirstQuestion || uiState.isSubmitting
                                ? null
                                : onPrevious,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            AppSpacing.minTouchTarget,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                        child: const Text('Câu trước'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      flex: 2,
                      child: uiState.isLastQuestion
                          ? PrimaryButton(
                              key: const ValueKey('quiz_submit_button'),
                              label: 'Nộp bài',
                              icon: Icons.check_rounded,
                              isLoading: uiState.isSubmitting,
                              onPressed: uiState.isSubmitting ? null : onSubmit,
                            )
                          : PrimaryButton(
                              key: const ValueKey('quiz_next_button'),
                              label: 'Câu tiếp theo',
                              icon: Icons.arrow_forward_rounded,
                              onPressed: uiState.isSubmitting ? null : onNext,
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
    SmartStudySemanticColors semantic,
    bool disableAnimations,
    QuizQuestionModel? question,
  ) {
    if (uiState.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: LoadingSkeletonList(itemCount: 4, itemHeight: 72),
      );
    }

    if (uiState.loadError != null && uiState.quiz == null) {
      return ErrorRetryView(
        message: uiState.loadError!,
        onRetry: onRetryLoad,
      );
    }

    if (question == null) {
      return EmptyStateView(
        icon: Icons.quiz_outlined,
        title: 'Không có câu hỏi',
        description: 'Bài trắc nghiệm này chưa có câu hỏi nào.',
        actionLabel: 'Tải lại',
        onAction: onRetryLoad,
      );
    }

    final selectedOption = uiState.selectedOptionForCurrent;

    return Column(
      children: <Widget>[
        if (disableAnimations)
          LinearProgressIndicator(value: uiState.progress)
        else
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: uiState.progress),
            duration: const Duration(milliseconds: 220),
            curve: Curves.fastOutSlowIn,
            builder: (context, value, _) =>
                LinearProgressIndicator(value: value),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (question.topic != null &&
                    question.topic!.trim().isNotEmpty) ...<Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: semantic.infoContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        question.topic!,
                        style: textTheme.labelSmall?.copyWith(
                          color: semantic.onInfoContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                SmartStudyCard(
                  child: Text(
                    question.prompt,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                for (int i = 0; i < question.options.length; i++) ...<Widget>[
                  _QuizOptionCard(
                    key: ValueKey('quiz_option_${question.id}_$i'),
                    label: i < _optionLabels.length ? _optionLabels[i] : '${i + 1}',
                    text: question.options[i],
                    selected: selectedOption == i,
                    enabled: !uiState.isSubmitting,
                    onTap: () => onSelectOption(i),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (uiState.submitError != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: semantic.errorContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      uiState.submitError!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: semantic.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuizOptionCard extends StatelessWidget {
  const _QuizOptionCard({
    required this.label,
    required this.text,
    required this.selected,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final String text;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      width: double.infinity,
      child: Material(
        color: selected ? colorScheme.primaryContainer : colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? colorScheme.primary
                          : colorScheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      label,
                      style: textTheme.labelLarge?.copyWith(
                        color: selected
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      text,
                      style: textTheme.bodyMedium?.copyWith(
                        color: selected
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurface,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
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
