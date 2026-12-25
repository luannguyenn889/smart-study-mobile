import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../data/models/chat_models.dart';
import '../navigation/tutor_routes.dart';
import 'tutor_sessions_view_model.dart';

/// Màn danh sách phiên hỏi đáp AI Gia sư (kết nối Riverpod ViewModel).
class TutorSessionsScreen extends ConsumerStatefulWidget {
  const TutorSessionsScreen({super.key});

  @override
  ConsumerState<TutorSessionsScreen> createState() =>
      _TutorSessionsScreenState();
}

class _TutorSessionsScreenState extends ConsumerState<TutorSessionsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(tutorSessionsViewModelProvider).load();
    });
  }

  Future<void> _startNewSession() async {
    final vm = ref.read(tutorSessionsViewModelProvider);
    final state = vm.state;
    if (state.courses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Chưa có môn học nào. Hãy tạo môn và tải PDF READY ở Thư viện.',
          ),
        ),
      );
      return;
    }

    final selection = await showModalBottomSheet<CourseDocumentSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.85;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Consumer(
            builder: (consumerContext, consumerRef, _) {
              final currentVm = consumerRef.watch(tutorSessionsViewModelProvider);
              return CourseDocumentPickerSheet(
                title: 'Chọn tài liệu để hỏi AI',
                courses: currentVm.state.courses,
                documents: currentVm.state.documents,
                initialCourseId: currentVm.state.selectedCourseFilterId,
                reindexingDocumentIds: currentVm.state.reindexingDocumentIds,
                onReindexDocument: (doc) async {
                  final error = await currentVm.reindexDocument(doc.id);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          error ??
                              'Đang lập chỉ mục lại "${doc.filename}" với mô hình RAG hiện tại...',
                        ),
                      ),
                    );
                },
                onApply: (sel) => Navigator.of(sheetContext).pop(sel),
              );
            },
          ),
        );
      },
    );
    if (selection == null || !mounted) return;

    await context.push(
      TutorRoutes.newChatPath(
        courseId: selection.courseId,
        documentIds: selection.documentIds,
      ),
    );
    if (mounted) {
      ref.read(tutorSessionsViewModelProvider).load(isRefresh: true);
    }
  }

  Future<void> _openSession(ChatSessionModel session) async {
    await context.push(
      TutorRoutes.chatPath(
        session.id,
        courseId: session.courseId,
      ),
    );
    if (mounted) {
      ref.read(tutorSessionsViewModelProvider).load(isRefresh: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(tutorSessionsViewModelProvider);
    return TutorSessionsView(
      uiState: vm.state,
      onRefresh: () => vm.load(isRefresh: true),
      onSelectCourseFilter: vm.setCourseFilter,
      onStartNewSession: _startNewSession,
      onOpenSession: _openSession,
      onOpenDemo: () => context.push(TutorRoutes.demo),
    );
  }
}

/// Widget trình bày stateless cho danh sách phiên hỏi đáp AI Gia sư.
class TutorSessionsView extends StatelessWidget {
  const TutorSessionsView({
    super.key,
    required this.uiState,
    required this.onRefresh,
    required this.onSelectCourseFilter,
    required this.onStartNewSession,
    required this.onOpenSession,
    this.onOpenDemo,
  });

  final TutorSessionsUiState uiState;
  final Future<void> Function() onRefresh;
  final ValueChanged<String?> onSelectCourseFilter;
  final VoidCallback onStartNewSession;
  final ValueChanged<ChatSessionModel> onOpenSession;
  final VoidCallback? onOpenDemo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semanticColors = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: SmartStudyTopBar(
        title: 'AI Gia sư',
        subtitle: uiState.isOfflineCacheShown
            ? 'Đang hiển thị bản lưu ngoại tuyến'
            : 'Hỏi đáp kèm trích dẫn trang gốc',
        actions: [
          if (onOpenDemo != null)
            IconButton(
              tooltip: 'Mở bản Demo mẫu Sprint 1',
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              onPressed: onOpenDemo,
              icon: const Icon(Icons.science_outlined),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('tutor_new_session_fab'),
        onPressed: onStartNewSession,
        icon: const ExcludeSemantics(child: Icon(Icons.auto_awesome_rounded)),
        label: const Text('Hỏi AI mới'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (uiState.isOfflineCacheShown)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                color: semanticColors.warningContainer,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.wifi_off_rounded,
                        size: AppIconSize.sm,
                        color: semanticColors.onWarningContainer,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Chưa cập nhật được từ máy chủ — đang xem lịch sử đã lưu.',
                        style: textTheme.labelSmall?.copyWith(
                          color: semanticColors.onWarningContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (uiState.courses.isNotEmpty)
              SizedBox(
                height: 56,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: uiState.courses.length + 1,
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final selected = uiState.selectedCourseFilterId == null;
                      return ChoiceChip(
                        key: const ValueKey('tutor_filter_all'),
                        selected: selected,
                        showCheckmark: false,
                        label: const Text('Tất cả'),
                        onSelected: (_) => onSelectCourseFilter(null),
                      );
                    }
                    final course = uiState.courses[index - 1];
                    final selected =
                        uiState.selectedCourseFilterId == course.id;
                    return ChoiceChip(
                      key: ValueKey('tutor_filter_${course.id}'),
                      selected: selected,
                      showCheckmark: false,
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      onSelected: (_) => onSelectCourseFilter(course.id),
                    );
                  },
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: onRefresh,
                child: _buildContent(context, colorScheme, textTheme),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    if (uiState.isLoading) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.listBottomPadding,
        ),
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, __) => const LoadingSkeleton(height: 84),
      );
    }

    if (uiState.errorMessage != null && uiState.sessions.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          ErrorRetryView(
            message: uiState.errorMessage!,
            onRetry: onRefresh,
          ),
        ],
      );
    }

    final sessions = uiState.filteredSessions;
    if (sessions.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          EmptyStateView(
            icon: Icons.forum_outlined,
            title: 'Chưa có cuộc trò chuyện nào',
            description:
                'Chọn môn học và giáo trình PDF đã phân tích xong để bắt đầu hỏi đáp với AI Gia sư.',
            actionLabel: 'Bắt đầu hỏi AI',
            onAction: onStartNewSession,
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.listBottomPadding,
      ),
      itemCount: sessions.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        final session = sessions[index];
        final dateLabel =
            '${session.updatedAt.day.toString().padLeft(2, '0')}/'
            '${session.updatedAt.month.toString().padLeft(2, '0')}/'
            '${session.updatedAt.year}';
        return Semantics(
          button: true,
          label: 'Mở phiên hỏi đáp ${session.title}',
          child: SmartStudyCard(
            key: ValueKey('session_${session.id}'),
            onTap: () => onOpenSession(session),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: colorScheme.primary,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${uiState.courseNameFor(session.courseId)} • $dateLabel',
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
                ExcludeSemantics(
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
