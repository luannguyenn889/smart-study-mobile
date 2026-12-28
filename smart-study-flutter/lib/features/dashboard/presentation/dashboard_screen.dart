import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/common/session_controller.dart';
import '../../../core/designsystem/designsystem.dart';
import '../../courses/data/course_model.dart';
import '../../courses/navigation/library_routes.dart';
import '../../flashcards/navigation/flashcards_routes.dart';
import '../../progress/navigation/progress_routes.dart';
import '../../quiz/navigation/quiz_routes.dart';
import '../../tutor/navigation/tutor_routes.dart';
import 'dashboard_event.dart';
import 'dashboard_ui_state.dart';
import 'dashboard_view_model.dart';

/// Màn Trang chủ học tập (TV2 – đã nối dữ liệu thật cho Sprint 3).
/// Lớp này chỉ đọc state từ ViewModel và xử lý sự kiện điều hướng một lần.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  StreamSubscription<DashboardEvent>? _eventSub;

  @override
  void initState() {
    super.initState();
    _eventSub = ref
        .read(dashboardViewModelProvider.notifier)
        .events
        .listen(_handleEvent);
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }

  void _handleEvent(DashboardEvent event) {
    if (!mounted) return;
    switch (event) {
      case OpenTutorEvent():
        context.push(TutorRoutes.root);
      case OpenQuizEvent():
        context.go(QuizRoutes.quiz);
      case OpenLibraryEvent():
        context.go(LibraryRoutes.library);
      case OpenFlashcardsEvent():
        context.push(FlashcardsRoutes.root);
      case OpenProgressEvent():
        context.go(ProgressRoutes.progress);
      case OpenCourseDetailEvent(:final courseId):
        context.pushNamed(
          LibraryRoutes.courseDetailsName,
          pathParameters: <String, String>{'courseId': courseId},
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final uiState = ref.watch(dashboardViewModelProvider);
    final viewModel = ref.read(dashboardViewModelProvider.notifier);

    return DashboardContent(
      userName: session.user?.fullName ?? 'bạn',
      uiState: uiState,
      onRefresh: viewModel.load,
      onOpenTutor: viewModel.onOpenTutor,
      onOpenQuiz: viewModel.onOpenQuiz,
      onOpenLibrary: viewModel.onOpenLibrary,
      onOpenFlashcards: viewModel.onOpenFlashcards,
      onOpenProgress: viewModel.onOpenProgress,
      onOpenCourse: viewModel.onOpenCourse,
    );
  }
}

/// Widget trình bày stateless cho màn Trang chủ (nhận state + callback để dễ test).
/// Bố cục gồm 3 khối ưu tiên theo `design-rule.md`:
/// 1. Lời chào & Card tiến độ 7 ngày gần nhất
/// 2. Banner gọi nhanh AI Gia sư
/// 3. Tiếp tục học (tối đa 3 môn) & Ôn tập hôm nay (Quiz + Flashcards)
class DashboardContent extends StatelessWidget {
  const DashboardContent({
    super.key,
    required this.userName,
    required this.uiState,
    required this.onRefresh,
    required this.onOpenTutor,
    required this.onOpenQuiz,
    required this.onOpenLibrary,
    required this.onOpenCourse,
    this.onOpenFlashcards,
    this.onOpenProgress,
  });

  final String userName;
  final DashboardUiState uiState;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenTutor;
  final VoidCallback onOpenQuiz;
  final VoidCallback onOpenLibrary;
  final VoidCallback? onOpenFlashcards;
  final VoidCallback? onOpenProgress;
  final ValueChanged<String> onOpenCourse;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(
            key: const PageStorageKey<String>('dashboard_scroll_list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.listBottomPadding,
            ),
            children: <Widget>[
              _GreetingHeader(userName: userName),
              const SizedBox(height: AppSpacing.lg),
              _WeeklyProgressCard(
                uiState: uiState,
                onTap: onOpenProgress,
              ),
              const SizedBox(height: AppSpacing.lg),
              _AiTutorBanner(onOpenTutor: onOpenTutor),
              const SizedBox(height: AppSpacing.xl),
              _ContinueLearningSection(
                uiState: uiState,
                onRefresh: onRefresh,
                onOpenLibrary: onOpenLibrary,
                onOpenCourse: onOpenCourse,
              ),
              const SizedBox(height: AppSpacing.xl),
              _TodayPracticeSection(
                dueFlashcardsCount: uiState.dueFlashcardsCount,
                onOpenQuiz: onOpenQuiz,
                onOpenFlashcards: onOpenFlashcards,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.userName});

  final String userName;

  String get _shortName {
    final parts = userName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'bạn';
    return parts.last;
  }

  String get _avatarInitial {
    final name = _shortName;
    return name.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Xin chào, $_shortName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.headlineMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Hôm nay bạn muốn học gì?',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        CircleAvatar(
          radius: 22,
          backgroundColor: colorScheme.primaryContainer,
          foregroundColor: colorScheme.primary,
          child: Text(
            _avatarInitial,
            style: textTheme.titleMedium?.copyWith(color: colorScheme.primary),
          ),
        ),
      ],
    );
  }
}

/// Khối 1: Card tiến độ 7 ngày gần nhất nối dữ liệu thật từ `GET /progress/summary`.
class _WeeklyProgressCard extends StatelessWidget {
  const _WeeklyProgressCard({required this.uiState, this.onTap});

  final DashboardUiState uiState;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final summary = uiState.progressSummary;
    final streakDays = uiState.streakDays;
    final scoreText = uiState.totalQuizzesTaken > 0
        ? '${uiState.averageQuizScore.toStringAsFixed(0)}%'
        : 'Chưa có';
    final durationText = uiState.totalStudyHours != null
        ? '${uiState.totalStudyHours!.toStringAsFixed(1)} giờ học'
        : 'Chưa có dữ liệu thời lượng';

    return SmartStudyCard(
      key: const ValueKey<String>('dashboard_progress_card'),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: semantic.warningContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: semantic.onWarningContainer,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          '$streakDays ngày streak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: semantic.onWarningContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                Icons.chevron_right_rounded,
                size: AppIconSize.md,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Tiến độ 7 ngày gần nhất',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                scoreText,
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            summary == null
                ? 'Đang đồng bộ thống kê học tập...'
                : '${uiState.totalQuizzesTaken} bài quiz • $durationText',
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (summary != null && uiState.totalQuizzesTaken > 0) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: (uiState.averageQuizScore / 100).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: colorScheme.outlineVariant,
                color: colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Khối 2: Banner gọi nhanh AI Gia sư (1 chạm).
class _AiTutorBanner extends StatelessWidget {
  const _AiTutorBanner({required this.onOpenTutor});

  final VoidCallback onOpenTutor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SmartStudyCard(
      backgroundColor: colorScheme.primaryContainer,
      onTap: onOpenTutor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colorScheme.surface,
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
                      'AI Gia sư',
                      style: textTheme.titleMedium?.copyWith(
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Hỏi đáp kiến thức trực tiếp từ giáo trình PDF',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            key: const ValueKey<String>('dashboard_open_tutor_button'),
            label: 'Hỏi ngay',
            icon: Icons.arrow_forward_rounded,
            onPressed: onOpenTutor,
          ),
        ],
      ),
    );
  }
}

/// Khối 3A: Tiếp tục học (tối đa 3 môn gần nhất + đủ 4 trạng thái Loading/Empty/Error/Success).
class _ContinueLearningSection extends StatelessWidget {
  const _ContinueLearningSection({
    required this.uiState,
    required this.onRefresh,
    required this.onOpenLibrary,
    required this.onOpenCourse,
  });

  final DashboardUiState uiState;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenLibrary;
  final ValueChanged<String> onOpenCourse;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final recentCourses = uiState.recentCourses;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text('Tiếp tục học', style: textTheme.titleMedium),
            ),
            TextButton(
              key: const ValueKey<String>('dashboard_see_all_courses_button'),
              onPressed: onOpenLibrary,
              child: const Text('Xem tất cả'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (uiState.isLoading && !uiState.hasLoaded)
          const LoadingSkeletonList(itemCount: 3, itemHeight: 76)
        else if (uiState.errorMessage != null && recentCourses.isEmpty)
          ErrorRetryView(
            title: 'Không tải được môn học',
            message: uiState.errorMessage!,
            onRetry: () => onRefresh(),
          )
        else if (recentCourses.isEmpty)
          SmartStudyCard(
            padding: EdgeInsets.zero,
            child: EmptyStateView(
              icon: Icons.menu_book_rounded,
              title: 'Chưa có môn học nào',
              description:
                  'Vào Thư viện để tạo môn học và tải lên giáo trình PDF đầu tiên.',
              actionLabel: 'Mở Thư viện',
              onAction: onOpenLibrary,
            ),
          )
        else ...<Widget>[
          for (var i = 0; i < recentCourses.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _DashboardCourseCard(
              key: ValueKey<String>(recentCourses[i].id),
              course: recentCourses[i],
              documentCount: uiState.documentCountFor(recentCourses[i].id),
              onTap: () => onOpenCourse(recentCourses[i].id),
            ),
          ],
          if (uiState.errorMessage != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _InlineRefreshErrorBanner(
              message: uiState.errorMessage!,
              onRetry: () => onRefresh(),
            ),
          ],
        ],
      ],
    );
  }
}

class _DashboardCourseCard extends StatelessWidget {
  const _DashboardCourseCard({
    super.key,
    required this.course,
    required this.documentCount,
    required this.onTap,
  });

  final CourseModel course;
  final int documentCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final accentColor = _parseHexColor(course.colorHex) ?? colorScheme.primary;
    final description = course.description?.trim() ?? '';
    final metadata = description.isNotEmpty
        ? '$description • $documentCount tài liệu'
        : '$documentCount tài liệu';

    return SmartStudyCard(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              Icons.menu_book_rounded,
              size: AppIconSize.md,
              color: accentColor,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  course.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  metadata,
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
            Icons.chevron_right_rounded,
            size: AppIconSize.md,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _InlineRefreshErrorBanner extends StatelessWidget {
  const _InlineRefreshErrorBanner({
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

/// Khối 3B: Ôn tập hôm nay (Quiz nhanh & Flashcards đến hạn).
class _TodayPracticeSection extends StatelessWidget {
  const _TodayPracticeSection({
    required this.dueFlashcardsCount,
    required this.onOpenQuiz,
    this.onOpenFlashcards,
  });

  final int dueFlashcardsCount;
  final VoidCallback onOpenQuiz;
  final VoidCallback? onOpenFlashcards;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Ôn tập hôm nay', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        SmartStudyCard(
          key: const ValueKey<String>('dashboard_open_quiz_card'),
          onTap: onOpenQuiz,
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: semantic.warningContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  Icons.quiz_rounded,
                  size: AppIconSize.md,
                  color: semantic.onWarningContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Quiz nhanh', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Tạo và làm bài trắc nghiệm theo tài liệu đã sẵn sàng',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                Icons.chevron_right_rounded,
                size: AppIconSize.md,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SmartStudyCard(
          key: const ValueKey<String>('dashboard_open_flashcards_card'),
          onTap: onOpenFlashcards,
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: semantic.accentPurpleContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  Icons.style_rounded,
                  size: AppIconSize.md,
                  color: semantic.onAccentPurpleContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Flashcards cần nhớ', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      dueFlashcardsCount > 0
                          ? '$dueFlashcardsCount thẻ đến hạn hôm nay'
                          : 'Chưa có thẻ đến hạn hôm nay',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onOpenFlashcards != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.chevron_right_rounded,
                  size: AppIconSize.md,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Color? _parseHexColor(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final clean = hex.replaceFirst('#', '').trim();
  if (clean.length != 6 && clean.length != 8) return null;
  final value = int.tryParse(clean, radix: 16);
  if (value == null) return null;
  return clean.length == 6 ? Color(0xFF000000 | value) : Color(value);
}
