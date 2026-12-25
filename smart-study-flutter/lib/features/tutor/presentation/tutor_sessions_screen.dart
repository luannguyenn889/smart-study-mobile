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
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(tutorSessionsViewModelProvider).load();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  void _clearFilters() {
    _searchController.clear();
    ref.read(tutorSessionsViewModelProvider).clearFilters();
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(tutorSessionsViewModelProvider);
    return TutorSessionsView(
      uiState: vm.state,
      searchController: _searchController,
      onRefresh: () => vm.load(isRefresh: true),
      onSelectCourseFilter: vm.setCourseFilter,
      onSearchChanged: vm.setSearchQuery,
      onClearFilters: _clearFilters,
      onStartNewSession: _startNewSession,
      onOpenSession: _openSession,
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
    this.searchController,
    this.onSearchChanged,
    this.onClearFilters,
    this.now,
  });

  final TutorSessionsUiState uiState;
  final TextEditingController? searchController;
  final Future<void> Function() onRefresh;
  final ValueChanged<String?> onSelectCourseFilter;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onClearFilters;
  final VoidCallback onStartNewSession;
  final ValueChanged<ChatSessionModel> onOpenSession;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semanticColors = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final showSearch =
        uiState.sessions.isNotEmpty || uiState.searchQuery.isNotEmpty;

    return Scaffold(
      appBar: SmartStudyTopBar(
        title: 'AI Gia sư',
        subtitle: uiState.isOfflineCacheShown
            ? 'Đang hiển thị bản lưu ngoại tuyến'
            : 'Hỏi đáp theo giáo trình & kiến thức AI',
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
            if (showSearch && onSearchChanged != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xs,
                ),
                child: TextField(
                  key: const ValueKey('tutor_sessions_search_field'),
                  controller: searchController,
                  onChanged: onSearchChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Tìm cuộc trò chuyện hoặc môn học...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: uiState.searchQuery.isNotEmpty
                        ? IconButton(
                            key: const ValueKey(
                              'tutor_sessions_clear_search_button',
                            ),
                            tooltip: 'Xóa tìm kiếm',
                            constraints: const BoxConstraints(
                              minWidth: AppSpacing.minTouchTarget,
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            onPressed: () {
                              searchController?.clear();
                              onSearchChanged!('');
                            },
                            icon: const Icon(Icons.close_rounded, size: 20),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                  ),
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
                        label: const Text('Tất cả', maxLines: 1, softWrap: false),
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
                          softWrap: false,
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
      if (uiState.sessions.isNotEmpty && uiState.hasActiveFilters) {
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            EmptyStateView(
              key: const ValueKey('tutor_sessions_no_results'),
              icon: Icons.search_off_rounded,
              title: 'Không tìm thấy cuộc trò chuyện',
              description:
                  'Thử từ khóa khác hoặc chọn lại tất cả môn học để xem toàn bộ lịch sử.',
              actionLabel: onClearFilters != null ? 'Xóa bộ lọc' : null,
              onAction: onClearFilters,
            ),
          ],
        );
      }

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

    final referenceNow = (now ?? DateTime.now()).toLocal();
    final grouped = _groupSessionsByTime(sessions, referenceNow);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.listBottomPadding,
      ),
      children: [
        for (var g = 0; g < grouped.length; g++) ...[
          Padding(
            padding: EdgeInsets.only(
              top: g == 0 ? AppSpacing.xs : AppSpacing.lg,
              bottom: AppSpacing.sm,
            ),
            child: Text(
              grouped[g].label,
              key: ValueKey('session_group_${grouped[g].key}'),
              style: textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (var i = 0; i < grouped[g].items.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            _SessionCard(
              session: grouped[g].items[i],
              courseName: uiState.courseNameFor(grouped[g].items[i].courseId),
              relativeTime: formatRelativeSessionTime(
                grouped[g].items[i].updatedAt,
                referenceNow,
              ),
              onTap: () => onOpenSession(grouped[g].items[i]),
            ),
          ],
        ],
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.courseName,
    required this.relativeTime,
    required this.onTap,
  });

  final ChatSessionModel session;
  final String courseName;
  final String relativeTime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: 'Mở phiên hỏi đáp ${session.title}, $courseName, $relativeTime',
      child: SmartStudyCard(
        key: ValueKey('session_${session.id}'),
        onTap: onTap,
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
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '$courseName • $relativeTime',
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
  }
}

class _SessionGroup {
  const _SessionGroup({
    required this.key,
    required this.label,
    required this.items,
  });

  final String key;
  final String label;
  final List<ChatSessionModel> items;
}

List<_SessionGroup> _groupSessionsByTime(
  List<ChatSessionModel> sessions,
  DateTime nowLocal,
) {
  final todayStart = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
  final sevenDaysAgoStart = todayStart.subtract(const Duration(days: 6));

  final today = <ChatSessionModel>[];
  final lastWeek = <ChatSessionModel>[];
  final older = <ChatSessionModel>[];

  for (final session in sessions) {
    final local = session.updatedAt.toLocal();
    final sessionDay = DateTime(local.year, local.month, local.day);
    if (!sessionDay.isBefore(todayStart)) {
      today.add(session);
    } else if (!sessionDay.isBefore(sevenDaysAgoStart)) {
      lastWeek.add(session);
    } else {
      older.add(session);
    }
  }

  return [
    if (today.isNotEmpty)
      _SessionGroup(key: 'today', label: 'Hôm nay', items: today),
    if (lastWeek.isNotEmpty)
      _SessionGroup(key: 'week', label: '7 ngày qua', items: lastWeek),
    if (older.isNotEmpty)
      _SessionGroup(key: 'older', label: 'Cũ hơn', items: older),
  ];
}

/// Định dạng thời gian tương đối tiếng Việt ngắn gọn cho danh sách phiên chat.
String formatRelativeSessionTime(DateTime timestamp, DateTime nowLocal) {
  final local = timestamp.toLocal();
  final diff = nowLocal.difference(local);

  if (!diff.isNegative && diff.inMinutes < 1) {
    return 'Vừa xong';
  }
  if (!diff.isNegative && diff.inMinutes < 60) {
    return '${diff.inMinutes} phút trước';
  }

  final todayStart = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
  final sessionDay = DateTime(local.year, local.month, local.day);
  final dayDiff = todayStart.difference(sessionDay).inDays;

  if (dayDiff == 0 && !diff.isNegative) {
    return '${diff.inHours} giờ trước';
  }
  if (dayDiff == 1) {
    return 'Hôm qua';
  }

  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/'
      '${local.year}';
}
