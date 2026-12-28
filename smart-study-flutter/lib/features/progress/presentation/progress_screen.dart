import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../quiz/navigation/quiz_routes.dart';
import '../../tutor/navigation/tutor_routes.dart';
import '../data/progress_models.dart';
import 'progress_event.dart';
import 'progress_ui_state.dart';
import 'progress_view_model.dart';
import 'weekly_activity_chart.dart';

/// Màn hình Tiến độ học tập (Sprint 3 – TV2).
/// Chỉ đọc state từ `ProgressViewModel` và lắng nghe sự kiện điều hướng một lần.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  StreamSubscription<ProgressEvent>? _eventSub;

  @override
  void initState() {
    super.initState();
    _eventSub = ref
        .read(progressViewModelProvider.notifier)
        .events
        .listen(_handleEvent);
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }

  void _handleEvent(ProgressEvent event) {
    if (!mounted) return;
    switch (event) {
      case PracticeWeakTopicQuizEvent(:final courseId, :final topic):
        context.go(
          QuizRoutes.hubWithParams(courseId: courseId, topic: topic),
        );
      case PracticeWeakTopicTutorEvent(:final courseId, :final topic):
        context.push(
          TutorRoutes.newChatPath(
            courseId: courseId,
            prompt: 'Giúp mình ôn tập lại chủ đề "$topic" và cho ví dụ dễ hiểu.',
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(progressViewModelProvider);
    final viewModel = ref.read(progressViewModelProvider.notifier);

    return ProgressContent(
      uiState: uiState,
      onRefresh: viewModel.load,
      onPracticeQuiz: viewModel.onPracticeWeakTopicWithQuiz,
      onPracticeTutor: viewModel.onPracticeWeakTopicWithTutor,
    );
  }
}

/// Widget trình bày stateless cho màn Tiến độ học tập (dễ test độc lập).
class ProgressContent extends StatelessWidget {
  const ProgressContent({
    super.key,
    required this.uiState,
    required this.onRefresh,
    required this.onPracticeQuiz,
    required this.onPracticeTutor,
  });

  final ProgressUiState uiState;
  final Future<void> Function() onRefresh;
  final ValueChanged<WeakTopicItem> onPracticeQuiz;
  final ValueChanged<WeakTopicItem> onPracticeTutor;

  @override
  Widget build(BuildContext context) {
    final summary = uiState.summary;

    return Scaffold(
      appBar: const SmartStudyTopBar(title: 'Tiến độ học tập'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: _buildBody(context, summary),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ProgressSummaryModel? summary) {
    if (uiState.isLoading && !uiState.hasLoaded) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.listBottomPadding,
        ),
        children: const <Widget>[
          LoadingSkeleton(height: 108),
          SizedBox(height: AppSpacing.lg),
          LoadingSkeleton(height: 200),
          SizedBox(height: AppSpacing.lg),
          LoadingSkeletonList(itemCount: 2, itemHeight: 88),
        ],
      );
    }

    if (summary == null && uiState.errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.listBottomPadding),
        children: <Widget>[
          ErrorRetryView(
            title: 'Không tải được tiến độ',
            message: uiState.errorMessage!,
            onRetry: () => onRefresh(),
          ),
        ],
      );
    }

    if (summary == null || summary.isCompletelyEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.listBottomPadding),
        children: <Widget>[
          EmptyStateView(
            icon: Icons.bar_chart_rounded,
            title: 'Chưa có dữ liệu tiến độ',
            description:
                'Hãy tạo môn học, làm bài trắc nghiệm hoặc ôn thẻ ghi nhớ để theo dõi kết quả học tập tại đây.',
            actionLabel: 'Làm mới',
            onAction: () => onRefresh(),
          ),
        ],
      );
    }

    return ListView(
      key: const PageStorageKey<String>('progress_scroll_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.listBottomPadding,
      ),
      children: <Widget>[
        if (uiState.errorMessage != null) ...<Widget>[
          _ProgressOfflineNotice(
            message: uiState.errorMessage!,
            onRetry: () => onRefresh(),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _SummaryMetricsRow(summary: summary),
        const SizedBox(height: AppSpacing.lg),
        WeeklyActivityChart(summary: summary),
        const SizedBox(height: AppSpacing.xl),
        _WeakTopicsSection(
          weakTopics: summary.weakTopics,
          onPracticeQuiz: onPracticeQuiz,
          onPracticeTutor: onPracticeTutor,
        ),
        if (summary.courses.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          _CourseProgressSection(courses: summary.courses),
        ],
      ],
    );
  }
}

/// 3 thẻ chỉ số chính: Chuỗi học, Điểm TB Quiz, Số bài hoàn thành.
class _SummaryMetricsRow extends StatelessWidget {
  const _SummaryMetricsRow({required this.summary});

  final ProgressSummaryModel summary;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final scoreText = summary.totalQuizzesTaken > 0
        ? '${summary.averageQuizScore.toStringAsFixed(1)}%'
        : '—';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: _MetricCard(
            icon: Icons.local_fire_department_rounded,
            iconBg: semantic.warningContainer,
            iconFg: semantic.onWarningContainer,
            value: '${summary.streakDays} ngày',
            label: 'Chuỗi học',
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _MetricCard(
            icon: Icons.emoji_events_rounded,
            iconBg: semantic.infoContainer,
            iconFg: semantic.onInfoContainer,
            value: scoreText,
            label: 'Điểm TB Quiz',
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _MetricCard(
            icon: Icons.check_circle_outline_rounded,
            iconBg: semantic.successContainer,
            iconFg: semantic.onSuccessContainer,
            value: '${summary.totalQuizzesTaken} bài',
            label: 'Hoàn thành',
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SmartStudyCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: AppIconSize.sm, color: iconFg),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mục Kiến thức cần cải thiện (Top 5 chủ đề yếu kèm nút Ôn tập / Hỏi AI).
class _WeakTopicsSection extends StatelessWidget {
  const _WeakTopicsSection({
    required this.weakTopics,
    required this.onPracticeQuiz,
    required this.onPracticeTutor,
  });

  final List<WeakTopicItem> weakTopics;
  final ValueChanged<WeakTopicItem> onPracticeQuiz;
  final ValueChanged<WeakTopicItem> onPracticeTutor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Kiến thức cần cải thiện', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        if (weakTopics.isEmpty)
          SmartStudyCard(
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.verified_outlined,
                  size: AppIconSize.md,
                  color: semantic.onSuccessContainer,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Chưa có chủ đề yếu nào. Làm thêm bài trắc nghiệm để hệ thống phát hiện phần cần ôn tập.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < weakTopics.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _WeakTopicCard(
              key: ValueKey<String>(
                'weak_topic_${weakTopics[i].courseId ?? ''}_${weakTopics[i].topic}',
              ),
              item: weakTopics[i],
              index: i,
              onPracticeQuiz: () => onPracticeQuiz(weakTopics[i]),
              onPracticeTutor: () => onPracticeTutor(weakTopics[i]),
            ),
          ],
      ],
    );
  }
}

class _WeakTopicCard extends StatelessWidget {
  const _WeakTopicCard({
    super.key,
    required this.item,
    required this.index,
    required this.onPracticeQuiz,
    required this.onPracticeTutor,
  });

  final WeakTopicItem item;
  final int index;
  final VoidCallback onPracticeQuiz;
  final VoidCallback onPracticeTutor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (item.courseName != null && item.courseName!.isNotEmpty)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      item.courseName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: semantic.errorContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  'Sai ${item.wrongCount} câu',
                  style: textTheme.labelSmall?.copyWith(
                    color: semantic.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            item.topic,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              PrimaryButton(
                key: ValueKey<String>('weak_topic_practice_quiz_$index'),
                label: 'Ôn tập',
                icon: Icons.quiz_outlined,
                onPressed: onPracticeQuiz,
                expand: false,
              ),
              OutlinedButton.icon(
                key: ValueKey<String>('weak_topic_practice_tutor_$index'),
                onPressed: onPracticeTutor,
                icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('Hỏi AI'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Danh sách tiến độ chi tiết theo từng môn học.
class _CourseProgressSection extends StatelessWidget {
  const _CourseProgressSection({required this.courses});

  final List<CourseProgressItem> courses;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Tiến độ theo môn học', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < courses.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          SmartStudyCard(
            key: ValueKey<String>(courses[i].courseId),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        courses[i].courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      courses[i].quizzesTaken > 0
                          ? '${courses[i].averageScore.toStringAsFixed(0)}%'
                          : 'Chưa làm bài',
                      style: textTheme.labelLarge?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${courses[i].documentsReady} tài liệu sẵn sàng • ${courses[i].quizzesTaken} bài quiz',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: (courses[i].averageScore / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: colorScheme.outlineVariant,
                    color: colorScheme.primary,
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

class _ProgressOfflineNotice extends StatelessWidget {
  const _ProgressOfflineNotice({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return SmartStudyCard(
      backgroundColor: semantic.errorContainer,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.wifi_off_rounded,
            size: AppIconSize.sm,
            color: semantic.onErrorContainer,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: semantic.onErrorContainer,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
