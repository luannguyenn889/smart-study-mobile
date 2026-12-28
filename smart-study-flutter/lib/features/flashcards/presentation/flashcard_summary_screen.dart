import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../dashboard/navigation/dashboard_routes.dart';
import '../data/models/flashcard_models.dart';
import '../navigation/flashcards_routes.dart';

/// Màn hình Hoàn thành phiên ôn tập Flashcards (Cụm 07 – TV4).
class FlashcardSummaryScreen extends StatelessWidget {
  const FlashcardSummaryScreen({this.summary, super.key});

  final FlashcardSessionSummary? summary;

  @override
  Widget build(BuildContext context) {
    final effectiveSummary =
        summary ??
        const FlashcardSessionSummary(
          totalReviewed: 0,
          ratingCounts: <FlashcardRating, int>{},
          outcomes: <FlashcardReviewOutcome>[],
        );

    return FlashcardSummaryView(
      summary: effectiveSummary,
      onBackToHub: () {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go(FlashcardsRoutes.root);
        }
      },
      onBackToHome: () => context.go(DashboardRoutes.home),
    );
  }
}

/// Widget trình bày stateless cho màn hình tổng kết phiên ôn thẻ.
class FlashcardSummaryView extends StatelessWidget {
  const FlashcardSummaryView({
    super.key,
    required this.summary,
    required this.onBackToHub,
    required this.onBackToHome,
  });

  final FlashcardSessionSummary summary;
  final VoidCallback onBackToHub;
  final VoidCallback onBackToHome;

  String _formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds;
    if (totalSeconds < 60) {
      return '${totalSeconds}s';
    }
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes}p ${seconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final recallPercent = summary.recallRate.round();

    return Scaffold(
      appBar: const SmartStudyTopBar(title: 'Tổng kết ôn thẻ'),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: <Widget>[
                  SmartStudyCard(
                    child: Column(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: semantic.successContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.task_alt_rounded,
                              size: AppIconSize.lg,
                              color: semantic.onSuccessContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Hoàn thành phiên ôn tập!',
                          textAlign: TextAlign.center,
                          style: textTheme.headlineMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          summary.courseTitle?.isNotEmpty == true
                              ? 'Bạn đã ôn ${summary.totalReviewed} thẻ thuộc môn ${summary.courseTitle}.'
                              : 'Bạn đã hoàn thành ${summary.totalReviewed} thẻ ghi nhớ và cập nhật lịch ôn SM-2.',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _MetricTile(
                                label: 'Đã ôn',
                                value: '${summary.totalReviewed}',
                                color: semantic.accentPurpleContainer,
                                textColor: semantic.onAccentPurpleContainer,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _MetricTile(
                                label: 'Tỷ lệ nhớ',
                                value: '$recallPercent%',
                                color: semantic.successContainer,
                                textColor: semantic.onSuccessContainer,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _MetricTile(
                                label: 'Thời gian',
                                value: _formatDuration(summary.elapsed),
                                color: semantic.infoContainer,
                                textColor: semantic.onInfoContainer,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Phân bố mức đánh giá', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  _RatingBreakdownGrid(summary: summary),
                  if (summary.outcomes.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Lịch ôn tập đã cập nhật',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (var i = 0; i < summary.outcomes.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      _OutcomeScheduleTile(
                        key: ValueKey<String>(
                          'summary_outcome_${summary.outcomes[i].card.id}',
                        ),
                        outcome: summary.outcomes[i],
                      ),
                    ],
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  PrimaryButton(
                    key: const ValueKey('flashcard_summary_hub_button'),
                    label: 'Quay lại Flashcards',
                    icon: Icons.style_rounded,
                    onPressed: onBackToHub,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    key: const ValueKey('flashcard_summary_home_button'),
                    onPressed: onBackToHome,
                    icon: const ExcludeSemantics(
                      child: Icon(Icons.home_outlined),
                    ),
                    label: const Text('Về Trang chủ'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.textColor,
  });

  final String label;
  final String value;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        children: <Widget>[
          Text(
            value,
            style: textTheme.titleLarge?.copyWith(color: textColor),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(color: textColor),
          ),
        ],
      ),
    );
  }
}

class _RatingBreakdownGrid extends StatelessWidget {
  const _RatingBreakdownGrid({required this.summary});

  final FlashcardSessionSummary summary;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    Widget tile(
      FlashcardRating rating,
      Color bg,
      Color fg,
      IconData icon,
    ) {
      final count = summary.countFor(rating);
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(icon, size: AppIconSize.sm, color: fg),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                rating.vietnameseLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(color: fg),
              ),
            ),
            Text(
              '$count',
              style: textTheme.titleMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: tile(
                FlashcardRating.again,
                semantic.errorContainer,
                semantic.onErrorContainer,
                Icons.replay_rounded,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: tile(
                FlashcardRating.hard,
                semantic.warningContainer,
                semantic.onWarningContainer,
                Icons.trending_down_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: tile(
                FlashcardRating.good,
                semantic.infoContainer,
                semantic.onInfoContainer,
                Icons.thumb_up_alt_outlined,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: tile(
                FlashcardRating.easy,
                semantic.successContainer,
                semantic.onSuccessContainer,
                Icons.bolt_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OutcomeScheduleTile extends StatelessWidget {
  const _OutcomeScheduleTile({super.key, required this.outcome});

  final FlashcardReviewOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final (bg, fg) = switch (outcome.rating) {
      FlashcardRating.again => (
        semantic.errorContainer,
        semantic.onErrorContainer,
      ),
      FlashcardRating.hard => (
        semantic.warningContainer,
        semantic.onWarningContainer,
      ),
      FlashcardRating.good => (
        semantic.infoContainer,
        semantic.onInfoContainer,
      ),
      FlashcardRating.easy => (
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
    };

    return SmartStudyCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  outcome.card.front,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        outcome.nextReviewSummary,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              outcome.rating.vietnameseLabel,
              style: textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
