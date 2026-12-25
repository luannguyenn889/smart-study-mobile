import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../../tutor/data/models/citation_item.dart';
import '../data/quiz_models.dart';
import '../navigation/quiz_routes.dart';
import 'quiz_result_view_model.dart';
import 'quiz_ui_state.dart';

class QuizResultScreen extends ConsumerWidget {
  const QuizResultScreen({
    required this.args,
    super.key,
  });

  final QuizResultArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uiState = ref.watch(quizResultViewModelProvider(args));
    final vm = ref.read(quizResultViewModelProvider(args).notifier);
    final openPdf = ref.read(quizOpenPdfPageProvider);

    return QuizResultView(
      uiState: uiState,
      onFilterChanged: vm.setFilter,
      onOpenCitation: (citation) {
        showCitationBottomSheet(
          context,
          citation: citation,
          onOpenPage: (documentId, page, excerpt) {
            openPdf(context, documentId, page, excerpt);
          },
        );
      },
      onRetake: () {
        context.pushReplacement(
          QuizRoutes.playPath(args.quiz.id),
          extra: args.quiz,
        );
      },
      onBackToHub: () => context.go(QuizRoutes.quiz),
    );
  }
}

class QuizResultView extends StatelessWidget {
  const QuizResultView({
    required this.uiState,
    required this.onFilterChanged,
    required this.onOpenCitation,
    required this.onRetake,
    required this.onBackToHub,
    super.key,
  });

  final QuizResultUiState uiState;
  final ValueChanged<QuizReviewFilter> onFilterChanged;
  final ValueChanged<CitationItem> onOpenCitation;
  final VoidCallback onRetake;
  final VoidCallback onBackToHub;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final result = uiState.result;
    final isPassing = result.score >= 50;
    final reviewItems = uiState.filteredReview;

    final formattedScore = result.score % 1 == 0
        ? '${result.score.toInt()}%'
        : '${result.score.toStringAsFixed(1)}%';

    return Scaffold(
      appBar: const SmartStudyTopBar(title: 'Kết quả & Giải thích'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.listBottomPadding,
          ),
          children: <Widget>[
            SmartStudyCard(
              child: Column(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs + 2,
                    ),
                    decoration: BoxDecoration(
                      color: isPassing
                          ? semantic.successContainer
                          : semantic.warningContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      isPassing ? 'Hoàn thành tốt' : 'Cần ôn tập thêm',
                      style: textTheme.labelSmall?.copyWith(
                        color: isPassing
                            ? semantic.onSuccessContainer
                            : semantic.onWarningContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    formattedScore,
                    key: const ValueKey('quiz_result_score'),
                    style: textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Đúng ${result.correctCount}/${result.totalQuestions} câu',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Thời gian làm bài: ${formatQuizDuration(uiState.elapsedSeconds)}',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: semantic.infoContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.info_outline_rounded,
                    size: AppIconSize.sm,
                    color: semantic.onInfoContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Câu hỏi và giải thích do AI tạo chỉ mang tính tham khảo. Hãy mở trang nguồn PDF để đối chiếu.',
                      style: textTheme.labelSmall?.copyWith(
                        color: semantic.onInfoContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final filter in QuizReviewFilter.values)
                  ChoiceChip(
                    key: ValueKey('quiz_filter_${filter.name}'),
                    label: Text(
                      switch (filter) {
                        QuizReviewFilter.all =>
                          '${filter.label} (${result.totalQuestions})',
                        QuizReviewFilter.wrongOnly =>
                          '${filter.label} (${uiState.wrongCount})',
                        QuizReviewFilter.correctOnly =>
                          '${filter.label} (${result.correctCount})',
                      },
                    ),
                    selected: uiState.filter == filter,
                    onSelected: (_) => onFilterChanged(filter),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (reviewItems.isEmpty)
              SmartStudyCard(
                child: Text(
                  uiState.filter == QuizReviewFilter.wrongOnly
                      ? 'Tuyệt vời! Bạn không trả lời sai câu nào.'
                      : 'Không có câu hỏi phù hợp với bộ lọc này.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (int i = 0; i < reviewItems.length; i++) ...<Widget>[
                _QuestionReviewCard(
                  key: ValueKey(reviewItems[i].questionId),
                  index: i + 1,
                  item: reviewItems[i],
                  onOpenCitation: onOpenCitation,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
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
                  key: const ValueKey('quiz_retake_button'),
                  onPressed: onRetake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(
                      AppSpacing.minTouchTarget,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: const Text('Làm lại'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: PrimaryButton(
                  key: const ValueKey('quiz_back_hub_button'),
                  label: 'Về Luyện tập',
                  onPressed: onBackToHub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuestionReviewCard extends StatelessWidget {
  const _QuestionReviewCard({
    required this.index,
    required this.item,
    required this.onOpenCitation,
    super.key,
  });

  final int index;
  final QuestionReviewModel item;
  final ValueChanged<CitationItem> onOpenCitation;

  static const List<String> _optionLabels = <String>['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final citation = item.toCitationItem();

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: item.isCorrect
                      ? semantic.successContainer
                      : semantic.errorContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      item.isCorrect
                          ? Icons.check_circle_outline_rounded
                          : Icons.cancel_outlined,
                      size: 16,
                      color: item.isCorrect
                          ? semantic.onSuccessContainer
                          : semantic.onErrorContainer,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      item.isCorrect ? 'Câu $index • Đúng' : 'Câu $index • Sai',
                      style: textTheme.labelSmall?.copyWith(
                        color: item.isCorrect
                            ? semantic.onSuccessContainer
                            : semantic.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            item.prompt,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (int i = 0; i < item.options.length; i++) ...<Widget>[
            _ReviewOptionRow(
              label: i < _optionLabels.length ? _optionLabels[i] : '${i + 1}',
              text: item.options[i],
              isCorrectOption: i == item.correctIndex,
              isSelectedWrong: i == item.selectedIndex && !item.isCorrect,
            ),
            const SizedBox(height: AppSpacing.xs + 2),
          ],
          if (item.selectedIndex < 0) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Bạn đã bỏ trống câu này.',
              style: textTheme.labelSmall?.copyWith(
                color: semantic.onWarningContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (item.explanation.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Giải thích',
                    style: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    item.explanation,
                    style: textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
          ],
          if (citation != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            CitationChip(
              citation: citation,
              onTap: () => onOpenCitation(citation),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewOptionRow extends StatelessWidget {
  const _ReviewOptionRow({
    required this.label,
    required this.text,
    required this.isCorrectOption,
    required this.isSelectedWrong,
  });

  final String label;
  final String text;
  final bool isCorrectOption;
  final bool isSelectedWrong;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    final bgColor = isCorrectOption
        ? semantic.successContainer
        : (isSelectedWrong
            ? semantic.errorContainer
            : colorScheme.surface);
    final fgColor = isCorrectOption
        ? semantic.onSuccessContainer
        : (isSelectedWrong
            ? semantic.onErrorContainer
            : colorScheme.onSurfaceVariant);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: isCorrectOption || isSelectedWrong
              ? fgColor.withValues(alpha: 0.35)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '$label. ',
            style: textTheme.bodyMedium?.copyWith(
              color: fgColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: textTheme.bodyMedium?.copyWith(
                color: fgColor,
                fontWeight: isCorrectOption || isSelectedWrong
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ),
          if (isCorrectOption)
            Icon(Icons.check_rounded, size: AppIconSize.sm, color: fgColor)
          else if (isSelectedWrong)
            Icon(Icons.close_rounded, size: AppIconSize.sm, color: fgColor),
        ],
      ),
    );
  }
}
