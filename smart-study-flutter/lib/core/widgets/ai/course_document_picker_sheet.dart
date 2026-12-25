import 'package:flutter/material.dart';

import 'ai_picker_models.dart';
import 'ai_semantic_colors.dart';

/// Mở BottomSheet chọn môn học và nhiều tài liệu PDF đã `READY`.
Future<CourseDocumentSelection?> showCourseDocumentPickerSheet(
  BuildContext context, {
  required List<SelectableCourse> courses,
  required List<SelectableDocument> documents,
  String? initialCourseId,
  List<String> initialDocumentIds = const [],
  Set<String> reindexingDocumentIds = const <String>{},
  ValueChanged<SelectableDocument>? onReindexDocument,
  bool isLoading = false,
  String? errorMessage,
  VoidCallback? onRetry,
  String title = 'Chọn môn học & tài liệu',
}) {
  return showModalBottomSheet<CourseDocumentSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.85;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: CourseDocumentPickerSheet(
          title: title,
          courses: courses,
          documents: documents,
          initialCourseId: initialCourseId,
          initialDocumentIds: initialDocumentIds,
          reindexingDocumentIds: reindexingDocumentIds,
          onReindexDocument: onReindexDocument,
          isLoading: isLoading,
          errorMessage: errorMessage,
          onRetry: onRetry,
          onApply: (selection) => Navigator.of(sheetContext).pop(selection),
        ),
      );
    },
  );
}

/// BottomSheet dùng chung cho Tutor (TV4), Quiz (TV1) và Flashcards (TV4).
///
/// Tuân thủ Clean Academic Material 3 (`03-library-courses.png`), `design-rule.md`
/// và `ui-ux-pro-max`: chỉ cho chọn tài liệu `READY`, khóa tài liệu đang xử lý
/// kèm nhãn chữ + icon rõ ràng, touch target ≥ 48dp, hỗ trợ Light/Dark Mode.
class CourseDocumentPickerSheet extends StatefulWidget {
  const CourseDocumentPickerSheet({
    super.key,
    required this.courses,
    required this.documents,
    required this.onApply,
    this.title = 'Chọn môn học & tài liệu',
    this.initialCourseId,
    this.initialDocumentIds = const [],
    this.reindexingDocumentIds = const <String>{},
    this.onReindexDocument,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
  });

  final String title;
  final List<SelectableCourse> courses;
  final List<SelectableDocument> documents;
  final String? initialCourseId;
  final List<String> initialDocumentIds;
  final Set<String> reindexingDocumentIds;
  final ValueChanged<SelectableDocument>? onReindexDocument;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ValueChanged<CourseDocumentSelection> onApply;

  @override
  State<CourseDocumentPickerSheet> createState() =>
      _CourseDocumentPickerSheetState();
}

class _CourseDocumentPickerSheetState extends State<CourseDocumentPickerSheet> {
  String? _selectedCourseId;
  late Set<String> _selectedDocumentIds;

  @override
  void initState() {
    super.initState();
    _selectedCourseId = _resolveInitialCourseId();
    _selectedDocumentIds = _filterValidInitialDocs(_selectedCourseId);
  }

  @override
  void didUpdateWidget(covariant CourseDocumentPickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courses != widget.courses ||
        oldWidget.initialCourseId != widget.initialCourseId) {
      if (_selectedCourseId == null ||
          !widget.courses.any((c) => c.id == _selectedCourseId)) {
        _selectedCourseId = _resolveInitialCourseId();
        _selectedDocumentIds = _filterValidInitialDocs(_selectedCourseId);
      }
    }
  }

  String? _resolveInitialCourseId() {
    if (widget.initialCourseId != null &&
        widget.courses.any((c) => c.id == widget.initialCourseId)) {
      return widget.initialCourseId;
    }
    return widget.courses.isNotEmpty ? widget.courses.first.id : null;
  }

  Set<String> _filterValidInitialDocs(String? courseId) {
    if (courseId == null) return <String>{};
    final readyIds = widget.documents
        .where((doc) => doc.courseId == courseId && doc.isSelectable)
        .map((doc) => doc.id)
        .toSet();
    return widget.initialDocumentIds.where(readyIds.contains).toSet();
  }

  List<SelectableDocument> get _currentCourseDocs {
    if (_selectedCourseId == null) return const [];
    return widget.documents
        .where((doc) => doc.courseId == _selectedCourseId)
        .toList(growable: false);
  }

  List<SelectableDocument> get _currentReadyDocs =>
      _currentCourseDocs.where((doc) => doc.isSelectable).toList();

  void _selectCourse(String courseId) {
    if (_selectedCourseId == courseId) return;
    setState(() {
      _selectedCourseId = courseId;
      _selectedDocumentIds = <String>{};
    });
  }

  void _toggleDocument(SelectableDocument doc) {
    if (!doc.isSelectable) return;
    setState(() {
      if (_selectedDocumentIds.contains(doc.id)) {
        _selectedDocumentIds.remove(doc.id);
      } else {
        _selectedDocumentIds.add(doc.id);
      }
    });
  }

  void _toggleSelectAllReady() {
    final readyDocs = _currentReadyDocs;
    if (readyDocs.isEmpty) return;
    setState(() {
      final allSelected =
          readyDocs.every((doc) => _selectedDocumentIds.contains(doc.id));
      if (allSelected) {
        _selectedDocumentIds.clear();
      } else {
        _selectedDocumentIds = readyDocs.map((doc) => doc.id).toSet();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final readyDocs = _currentReadyDocs;
    final hasValidCourse = _selectedCourseId != null;
    final canApply = !widget.isLoading &&
        widget.errorMessage == null &&
        hasValidCourse &&
        readyDocs.isNotEmpty;

    return Material(
      color: colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colorScheme.outlineVariant),
            Flexible(child: _buildBody(context)),
            Divider(height: 1, color: colorScheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.isLoading &&
                      widget.errorMessage == null &&
                      hasValidCourse)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _buildSelectionSummary(readyDocs.length),
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      key: const ValueKey('picker_apply_button'),
                      onPressed: canApply
                          ? () {
                              widget.onApply(
                                CourseDocumentSelection(
                                  courseId: _selectedCourseId!,
                                  documentIds: _selectedDocumentIds.toList(
                                    growable: false,
                                  ),
                                ),
                              );
                            }
                          : null,
                      icon: const ExcludeSemantics(
                        child: Icon(Icons.check_rounded),
                      ),
                      label: const Text('Áp dụng'),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _buildSelectionSummary(int readyCount) {
    if (readyCount == 0) {
      return 'Môn học này chưa có tài liệu đã phân tích xong.';
    }
    if (_selectedDocumentIds.isEmpty) {
      return 'Mặc định dùng tất cả $readyCount tài liệu đã phân tích.';
    }
    return 'Đã chọn ${_selectedDocumentIds.length}/$readyCount tài liệu sẵn sàng.';
  }

  Widget _buildBody(BuildContext context) {
    if (widget.isLoading) {
      return const _PickerLoadingSkeleton();
    }
    if (widget.errorMessage != null) {
      return _PickerErrorState(
        message: widget.errorMessage!,
        onRetry: widget.onRetry,
      );
    }
    if (widget.courses.isEmpty) {
      return const _PickerEmptyState(
        icon: Icons.school_outlined,
        title: 'Chưa có môn học nào',
        subtitle: 'Hãy tạo môn học và tải tài liệu PDF trong mục Thư viện.',
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final courseDocs = _currentCourseDocs;
    final readyDocs = _currentReadyDocs;
    final allReadySelected = readyDocs.isNotEmpty &&
        readyDocs.every((doc) => _selectedDocumentIds.contains(doc.id));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Môn học',
            style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.courses.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final course = widget.courses[index];
                final isSelected = course.id == _selectedCourseId;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: 'Môn học ${course.name}',
                  child: ChoiceChip(
                    key: ValueKey('course_${course.id}'),
                    selected: isSelected,
                    showCheckmark: false,
                    avatar: ExcludeSemantics(
                      child: Icon(
                        isSelected
                            ? Icons.menu_book_rounded
                            : Icons.menu_book_outlined,
                        size: 18,
                        color: isSelected
                            ? colorScheme.onPrimary
                            : colorScheme.primary,
                      ),
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        course.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    onSelected: (_) => _selectCourse(course.id),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Tài liệu PDF (${courseDocs.length})',
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (readyDocs.length > 1)
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _toggleSelectAllReady,
                  child: Text(
                    allReadySelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả sẵn sàng',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (courseDocs.isEmpty)
            const _PickerEmptyState(
              icon: Icons.description_outlined,
              title: 'Chưa có tài liệu PDF',
              subtitle: 'Môn học này chưa có giáo trình nào để chọn.',
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: courseDocs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final doc = courseDocs[index];
                final isSelected = _selectedDocumentIds.contains(doc.id);
                return _DocumentOptionTile(
                  key: ValueKey('doc_${doc.id}'),
                  document: doc,
                  isSelected: isSelected,
                  isReindexing: widget.reindexingDocumentIds.contains(doc.id),
                  onReindex: widget.onReindexDocument == null
                      ? null
                      : () => widget.onReindexDocument!(doc),
                  onTap: doc.isSelectable ? () => _toggleDocument(doc) : null,
                );
              },
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Chỉ tài liệu đã phân tích xong mới có thể dùng để hỏi AI, '
                  'tạo Quiz hoặc Flashcards.',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DocumentOptionTile extends StatelessWidget {
  const _DocumentOptionTile({
    super.key,
    required this.document,
    required this.isSelected,
    required this.onTap,
    this.isReindexing = false,
    this.onReindex,
  });

  final SelectableDocument document;
  final bool isSelected;
  final VoidCallback? onTap;
  final bool isReindexing;
  final VoidCallback? onReindex;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = AiSemanticColors.of(context);
    final isSelectable = document.isSelectable;

    final (badgeBg, badgeFg, badgeIcon) = switch (document.status) {
      AiDocumentStatus.ready => (
          semanticColors.successContainer,
          semanticColors.onSuccessContainer,
          Icons.check_circle_rounded,
        ),
      AiDocumentStatus.processing => (
          semanticColors.warningContainer,
          semanticColors.onWarningContainer,
          Icons.hourglass_top_rounded,
        ),
      AiDocumentStatus.failed => (
          semanticColors.errorContainer,
          semanticColors.onErrorContainer,
          Icons.error_outline_rounded,
        ),
      AiDocumentStatus.uploaded => (
          semanticColors.infoContainer,
          semanticColors.onInfoContainer,
          Icons.cloud_upload_outlined,
        ),
    };

    final borderColor = isSelected
        ? colorScheme.primary
        : colorScheme.outlineVariant;
    final cardBg = isSelected
        ? colorScheme.primaryContainer.withValues(alpha: 0.45)
        : isSelectable
            ? colorScheme.surface
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.45);

    final metaParts = <String>[
      if (document.pageCount > 0) '${document.pageCount} trang',
      if (document.chunkCount > 0) '${document.chunkCount} đoạn RAG',
    ];
    final metaLabel = metaParts.join(' · ');

    final semanticsLabel = isSelectable
        ? '${document.filename}, ${document.status.vietnameseLabel}'
            '${metaLabel.isNotEmpty ? ', $metaLabel' : ''}'
        : '${document.filename}, ${document.status.vietnameseLabel}, '
            'không thể chọn';

    return Semantics(
      button: isSelectable,
      enabled: isSelectable,
      selected: isSelected,
      label: semanticsLabel,
      child: Opacity(
        opacity: isSelectable ? 1.0 : 0.72,
        child: Material(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: borderColor,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.description_outlined,
                          color: badgeFg,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            document.filename,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ExcludeSemantics(
                                      child: Icon(
                                        badgeIcon,
                                        size: 14,
                                        color: badgeFg,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        document.status.vietnameseLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: badgeFg,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (metaLabel.isNotEmpty)
                                Text(
                                  metaLabel,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          if (!isSelectable) ...[
                            const SizedBox(height: 4),
                            Text(
                              document.errorMessage ??
                                  document.status.disabledHint,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: document.status ==
                                        AiDocumentStatus.failed
                                    ? semanticColors.onErrorContainer
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (onReindex != null &&
                        (document.status == AiDocumentStatus.ready ||
                            document.status == AiDocumentStatus.failed ||
                            isReindexing))
                      IconButton(
                        key: ValueKey('reindex_${document.id}'),
                        tooltip: 'Lập chỉ mục lại RAG',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: isReindexing ? null : onReindex,
                        icon: isReindexing
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : Icon(
                                Icons.sync_rounded,
                                size: 20,
                                color: colorScheme.primary,
                              ),
                      ),
                    const SizedBox(width: 4),
                    ExcludeSemantics(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: isSelectable
                            ? Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: isSelected
                                    ? colorScheme.primary
                                    : colorScheme.outline,
                                size: 24,
                              )
                            : Icon(
                                Icons.lock_outline_rounded,
                                color: colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerLoadingSkeleton extends StatelessWidget {
  const _PickerLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final skeletonColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar({double width = double.infinity, double height = 16}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: skeletonColor,
          borderRadius: BorderRadius.circular(8),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(width: 96, height: 14),
          const SizedBox(height: 12),
          Row(
            children: [
              bar(width: 112, height: 40),
              const SizedBox(width: 8),
              bar(width: 112, height: 40),
            ],
          ),
          const SizedBox(height: 20),
          bar(width: 130, height: 14),
          const SizedBox(height: 12),
          bar(height: 68),
          const SizedBox(height: 10),
          bar(height: 68),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Đang tải danh sách tài liệu...',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerEmptyState extends StatelessWidget {
  const _PickerEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: colorScheme.primary),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerErrorState extends StatelessWidget {
  const _PickerErrorState({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = AiSemanticColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: semanticColors.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_rounded,
                size: 28,
                color: semanticColors.onErrorContainer,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Không thể tải tài liệu',
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                key: const ValueKey('picker_retry_button'),
                onPressed: onRetry,
                icon: const ExcludeSemantics(child: Icon(Icons.refresh_rounded)),
                label: const Text('Thử lại'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
