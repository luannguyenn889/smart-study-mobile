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

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  Future<void> _togglePinSession(ChatSessionModel session) async {
    final nowPinned = await ref
        .read(tutorSessionsViewModelProvider)
        .togglePinSession(session.id);
    _showSnackBar(
      nowPinned
          ? 'Đã ghim cuộc trò chuyện lên đầu danh sách.'
          : 'Đã bỏ ghim cuộc trò chuyện.',
    );
  }

  Future<void> _renameSession(ChatSessionModel session) async {
    final newTitle = await showDialog<String>(
      context: context,
      builder: (_) => _RenameSessionDialog(initialTitle: session.title),
    );
    if (newTitle == null || !mounted) return;
    final error = await ref
        .read(tutorSessionsViewModelProvider)
        .renameSession(sessionId: session.id, title: newTitle);
    _showSnackBar(error ?? 'Đã đổi tên cuộc trò chuyện.');
  }

  Future<void> _deleteSession(ChatSessionModel session) async {
    final semanticColors = SmartStudySemanticColors.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        title: const Text('Xóa cuộc trò chuyện?'),
        content: Text(
          'Toàn bộ tin nhắn trong "${session.title}" sẽ bị xóa vĩnh viễn và không thể khôi phục.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(64, AppSpacing.minTouchTarget),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Giữ lại'),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(88, AppSpacing.minTouchTarget),
              backgroundColor: semanticColors.errorContainer,
              foregroundColor: semanticColors.onErrorContainer,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Xóa cuộc trò chuyện'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final error = await ref
        .read(tutorSessionsViewModelProvider)
        .deleteSession(session.id);
    _showSnackBar(error ?? 'Đã xóa cuộc trò chuyện.');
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
      onTogglePinSession: _togglePinSession,
      onRenameSession: _renameSession,
      onDeleteSession: _deleteSession,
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
    this.onTogglePinSession,
    this.onRenameSession,
    this.onDeleteSession,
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
  final ValueChanged<ChatSessionModel>? onTogglePinSession;
  final ValueChanged<ChatSessionModel>? onRenameSession;
  final ValueChanged<ChatSessionModel>? onDeleteSession;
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
    final entries = <_SessionListEntry>[];
    for (var g = 0; g < grouped.length; g++) {
      entries.add(
        _SectionHeaderEntry(
          key: grouped[g].key,
          label: grouped[g].label,
          isPinnedSection: grouped[g].key == 'pinned',
          isFirst: g == 0,
        ),
      );
      for (final item in grouped[g].items) {
        entries.add(_SessionItemEntry(item));
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.listBottomPadding,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        switch (entry) {
          case _SectionHeaderEntry(
            :final key,
            :final label,
            :final isPinnedSection,
            :final isFirst,
          ):
            return Padding(
              key: ValueKey('session_group_$key'),
              padding: EdgeInsets.only(
                top: isFirst ? AppSpacing.xs : AppSpacing.lg,
                bottom: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (isPinnedSection) ...[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: isPinnedSection
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            );
          case _SessionItemEntry(:final session):
            return Padding(
              key: ValueKey('session_row_${session.id}'),
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _SessionCard(
                session: session,
                courseName: uiState.courseNameFor(session.courseId),
                courseAccentColor:
                    _parseCourseHex(uiState.courseColorHexFor(session.courseId)) ??
                    colorScheme.primary,
                relativeTime: formatRelativeSessionTime(
                  session.updatedAt,
                  referenceNow,
                ),
                onTap: () => onOpenSession(session),
                onTogglePin: onTogglePinSession == null
                    ? null
                    : () => onTogglePinSession!(session),
                onRename: onRenameSession == null
                    ? null
                    : () => onRenameSession!(session),
                onDelete: onDeleteSession == null
                    ? null
                    : () => onDeleteSession!(session),
              ),
            );
        }
      },
    );
  }
}

sealed class _SessionListEntry {
  const _SessionListEntry();
}

final class _SectionHeaderEntry extends _SessionListEntry {
  const _SectionHeaderEntry({
    required this.key,
    required this.label,
    required this.isPinnedSection,
    required this.isFirst,
  });

  final String key;
  final String label;
  final bool isPinnedSection;
  final bool isFirst;
}

final class _SessionItemEntry extends _SessionListEntry {
  const _SessionItemEntry(this.session);

  final ChatSessionModel session;
}

enum _SessionMenuAction { togglePin, rename, delete }

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.courseName,
    required this.courseAccentColor,
    required this.relativeTime,
    required this.onTap,
    this.onTogglePin,
    this.onRename,
    this.onDelete,
  });

  final ChatSessionModel session;
  final String courseName;
  final Color courseAccentColor;
  final String relativeTime;
  final VoidCallback onTap;
  final VoidCallback? onTogglePin;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final semanticColors = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasActions =
        onTogglePin != null || onRename != null || onDelete != null;
    final preview = _sanitizePreview(session.lastMessagePreview);
    final metaParts = <String>[
      courseName,
      relativeTime,
      if (session.messageCount > 0) '${session.messageCount} tin nhắn',
    ];
    final metaLine = metaParts.join(' • ');

    return Semantics(
      button: true,
      label:
          'Mở phiên hỏi đáp ${session.title}, $metaLine'
          '${session.isPinned ? ', đã ghim' : ''}',
      child: SmartStudyCard(
        key: ValueKey('session_${session.id}'),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          hasActions ? AppSpacing.xs : AppSpacing.md,
          AppSpacing.md,
        ),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: courseAccentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  session.isPinned
                      ? Icons.push_pin_rounded
                      : Icons.auto_awesome_rounded,
                  color: courseAccentColor,
                  size: 21,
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
                  if (preview != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: courseAccentColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          metaLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
            if (hasActions)
              PopupMenuButton<_SessionMenuAction>(
                key: ValueKey('session_menu_${session.id}'),
                tooltip: 'Tùy chọn cuộc trò chuyện',
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: colorScheme.onSurfaceVariant,
                ),
                constraints: const BoxConstraints(minWidth: 180),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: const Size(
                    AppSpacing.minTouchTarget,
                    AppSpacing.minTouchTarget,
                  ),
                ),
                onSelected: (action) {
                  switch (action) {
                    case _SessionMenuAction.togglePin:
                      onTogglePin?.call();
                    case _SessionMenuAction.rename:
                      onRename?.call();
                    case _SessionMenuAction.delete:
                      onDelete?.call();
                  }
                },
                itemBuilder: (context) => [
                  if (onTogglePin != null)
                    PopupMenuItem<_SessionMenuAction>(
                      value: _SessionMenuAction.togglePin,
                      child: Row(
                        children: [
                          Icon(
                            session.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            size: 20,
                            color: colorScheme.onSurface,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text(session.isPinned ? 'Bỏ ghim' : 'Ghim lên đầu'),
                        ],
                      ),
                    ),
                  if (onRename != null)
                    PopupMenuItem<_SessionMenuAction>(
                      value: _SessionMenuAction.rename,
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit_outlined,
                            size: 20,
                            color: colorScheme.onSurface,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          const Text('Đổi tên'),
                        ],
                      ),
                    ),
                  if (onDelete != null)
                    PopupMenuItem<_SessionMenuAction>(
                      value: _SessionMenuAction.delete,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 20,
                            color: semanticColors.onErrorContainer,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text(
                            'Xóa cuộc trò chuyện',
                            style: TextStyle(
                              color: semanticColors.onErrorContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              )
            else ...[
              const SizedBox(width: AppSpacing.sm),
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RenameSessionDialog extends StatefulWidget {
  const _RenameSessionDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      title: const Text('Đổi tên cuộc trò chuyện'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const ValueKey('rename_session_field'),
          controller: _controller,
          autofocus: true,
          maxLength: 255,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Tên cuộc trò chuyện',
            hintText: 'VD: Ôn tập Chương 4 - Tính đa hình',
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Vui lòng nhập tên cuộc trò chuyện.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(64, AppSpacing.minTouchTarget),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(80, AppSpacing.minTouchTarget),
          ),
          onPressed: _submit,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

String? _sanitizePreview(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'[#*`>_~]+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.isEmpty ? null : cleaned;
}

Color? _parseCourseHex(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final normalized = hex.replaceFirst('#', '');
  final value = int.tryParse(normalized, radix: 16);
  if (value == null) return null;
  if (normalized.length == 6) return Color(0xFF000000 | value);
  if (normalized.length == 8) return Color(value);
  return null;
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

  final pinned = <ChatSessionModel>[];
  final today = <ChatSessionModel>[];
  final lastWeek = <ChatSessionModel>[];
  final older = <ChatSessionModel>[];

  for (final session in sessions) {
    if (session.isPinned) {
      pinned.add(session);
      continue;
    }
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
    if (pinned.isNotEmpty)
      _SessionGroup(key: 'pinned', label: 'Đã ghim', items: pinned),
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
