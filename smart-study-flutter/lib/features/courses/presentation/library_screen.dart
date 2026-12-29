import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../documents/data/document_model.dart';
import '../navigation/library_routes.dart';
import '../data/course_model.dart';
import 'library_ui_state.dart';
import 'library_view_model.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  StreamSubscription<LibraryEvent>? _events;

  @override
  void initState() {
    super.initState();
    _events = ref.read(libraryViewModelProvider.notifier).events.listen((
      event,
    ) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(event.message)));
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryViewModelProvider);
    final viewModel = ref.read(libraryViewModelProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Thư viện của tôi')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: state.courses.isEmpty || state.isUploading
            ? null
            : () => _uploadToCourse(state.courses),
        icon: Icon(
          state.isUploading
              ? Icons.hourglass_empty_rounded
              : Icons.upload_file_rounded,
        ),
        label: Text(state.isUploading ? 'Đang tải...' : 'Tải PDF'),
      ),
      body: RefreshIndicator(
        onRefresh: viewModel.load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            TextField(
              key: const ValueKey('library-search'),
              onChanged: viewModel.setSearchQuery,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Tìm môn học hoặc tài liệu',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            _SectionHeader(
              title: 'Môn học',
              actionLabel: 'Tạo môn',
              onAction: () => _editCourse(context, viewModel),
            ),
            const SizedBox(height: 8),
            if (state.isLoading && !state.hasLoaded)
              const _LoadingMessage(message: 'Đang tải thư viện...')
            else if (state.filteredCourses.isEmpty)
              _EmptyMessage(
                icon: Icons.menu_book_outlined,
                message: state.searchQuery.isEmpty
                    ? 'Chưa có môn học. Hãy tạo môn đầu tiên.'
                    : 'Không tìm thấy môn học phù hợp.',
              )
            else
              ...state.filteredCourses.map(
                (course) => _CourseCard(
                  key: ValueKey<String>(course.id),
                  course: course,
                  documentCount: state.documents
                      .where((document) => document.courseId == course.id)
                      .length,
                  onTap: () => _openCourse(course),
                  onEdit: () => _editCourse(context, viewModel, course: course),
                  onDelete: () => _confirmDeleteCourse(course),
                ),
              ),
            const SizedBox(height: 24),
            Text('Tài liệu gần đây', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            _DocumentFilters(
              selected: state.filter,
              onSelected: viewModel.setFilter,
            ),
            const SizedBox(height: 8),
            if (state.visibleDocuments.isEmpty)
              const _EmptyMessage(
                icon: Icons.picture_as_pdf_outlined,
                message: 'Chưa có tài liệu trong danh sách này.',
              )
            else
              ...state.visibleDocuments
                  .take(12)
                  .map(
                    (document) => _DocumentCard(
                      key: ValueKey<String>(document.id),
                      document: document,
                      courseName: state.courses
                          .where((course) => course.id == document.courseId)
                          .firstOrNull
                          ?.name,
                      onTap: () => _openReader(document),
                      onDelete: () => _confirmDeleteDocument(document),
                      onRetry: () => viewModel.retryStatus(document.id),
                    ),
                  ),
            if (state.isOffline)
              const _OfflineNotice(
                message:
                    'Không có kết nối mạng. Dữ liệu đã lưu vẫn được giữ nguyên; '
                    'kéo xuống để thử lại.',
              ),
            if (state.errorMessage != null && !state.isOffline)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _RetryError(
                  message: state.errorMessage!,
                  onRetry: viewModel.load,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCourse(CourseModel course) async {
    final viewModel = ref.read(libraryViewModelProvider.notifier);
    viewModel.pausePolling();
    await context.pushNamed<void>(
      LibraryRoutes.courseDetailsName,
      pathParameters: {'courseId': course.id},
    );
    if (!mounted) return;
    viewModel.resumePolling();
    await viewModel.load();
  }

  void _openReader(DocumentModel document) {
    unawaited(
      context.push<void>(LibraryRoutes.readerLocation(documentId: document.id)),
    );
  }

  Future<void> _uploadToCourse(List<CourseModel> courses) async {
    if (courses.isEmpty) return;
    final course = courses.length == 1
        ? courses.single
        : await showModalBottomSheet<CourseModel>(
            context: context,
            builder: (context) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  const ListTile(title: Text('Chọn môn học')),
                  ...courses.map(
                    (item) => ListTile(
                      key: ValueKey<String>(item.id),
                      title: Text(item.name),
                      onTap: () => Navigator.pop(context, item),
                    ),
                  ),
                ],
              ),
            ),
          );
    if (course == null || !mounted) return;
    await _pickAndUpload(course.id);
  }

  Future<void> _pickAndUpload(String courseId) async {
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
    } on PlatformException {
      _showMessage('Không thể mở bộ chọn tệp. Vui lòng thử lại.');
      return;
    }
    if (!mounted || result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      _showMessage('Không đọc được tệp đã chọn. Vui lòng chọn lại.');
      return;
    }
    await ref
        .read(libraryViewModelProvider.notifier)
        .uploadPdf(courseId: courseId, filename: file.name, bytes: bytes);
  }

  Future<void> _editCourse(
    BuildContext context,
    LibraryViewModel viewModel, {
    CourseModel? course,
  }) async {
    final palette = _coursePalette(context);
    final initialColor =
        _parseCourseColor(course?.colorHex) ?? palette.first.color;
    await showDialog<void>(
      context: context,
      builder: (_) => _CourseEditorDialog(
        course: course,
        viewModel: viewModel,
        palette: palette,
        initialColor: initialColor,
      ),
    );
  }

  Future<void> _confirmDeleteCourse(CourseModel course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa môn học?'),
        content: Text(
          'Môn "${course.name}" và toàn bộ tài liệu thuộc môn sẽ bị xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryViewModelProvider.notifier).deleteCourse(course.id);
    }
  }

  Future<void> _confirmDeleteDocument(DocumentModel document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài liệu?'),
        content: Text('Tệp "${document.filename}" sẽ bị xóa khỏi môn học.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(libraryViewModelProvider.notifier)
          .deleteDocument(document.id);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class CourseDetailScreen extends ConsumerStatefulWidget {
  const CourseDetailScreen({required this.courseId, super.key});

  final String courseId;

  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(libraryViewModelProvider.notifier)
          .loadCourse(widget.courseId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryViewModelProvider);
    final viewModel = ref.read(libraryViewModelProvider.notifier);
    final course = state.activeCourse;
    if (course == null || course.id != widget.courseId) {
      return Scaffold(
        appBar: AppBar(),
        body: state.errorMessage == null
            ? const _LoadingMessage(message: 'Đang tải môn học...')
            : _RetryError(
                message: state.errorMessage!,
                onRetry: () => viewModel.loadCourse(widget.courseId),
              ),
      );
    }
    final documents = state.documents
        .where((document) => document.courseId == course.id)
        .toList(growable: false);
    final color =
        _parseCourseColor(course.colorHex) ??
        Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(course.name),
        actions: [
          IconButton(
            tooltip: 'Sửa môn học',
            onPressed: () => _editCourse(context, viewModel, course: course),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Xóa môn học',
            onPressed: () => _deleteCourse(course),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: state.isUploading ? null : () => _pickAndUpload(course.id),
        icon: Icon(
          state.isUploading
              ? Icons.hourglass_empty_rounded
              : Icons.upload_file_rounded,
        ),
        label: Text(state.isUploading ? 'Đang tải...' : 'Tải PDF'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: color,
                    child: const Icon(Icons.menu_book),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (course.description?.isNotEmpty == true) ...[
                          const SizedBox(height: 8),
                          Text(course.description!),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          course.colorHex ?? _colorHex(color),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Tài liệu PDF', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (state.isLoading && documents.isEmpty)
            const _LoadingMessage(message: 'Đang tải tài liệu...')
          else if (documents.isEmpty)
            const _EmptyMessage(
              icon: Icons.picture_as_pdf_outlined,
              message: 'Môn học chưa có tài liệu PDF.',
            )
          else
            ...documents.map(
              (document) => _DocumentCard(
                key: ValueKey<String>(document.id),
                document: document,
                onTap: () => _openReader(document),
                onDelete: () => _deleteDocument(document),
                onRetry: () => viewModel.retryStatus(document.id),
              ),
            ),
          if (state.errorMessage != null)
            _RetryError(
              message: state.errorMessage!,
              onRetry: () => viewModel.loadCourse(course.id),
            ),
        ],
      ),
    );
  }

  void _openReader(DocumentModel document) {
    unawaited(
      context.push<void>(LibraryRoutes.readerLocation(documentId: document.id)),
    );
  }

  Future<void> _editCourse(
    BuildContext context,
    LibraryViewModel viewModel, {
    required CourseModel course,
  }) async {
    final palette = _coursePalette(context);
    final initialColor =
        _parseCourseColor(course.colorHex) ?? palette.first.color;
    await showDialog<void>(
      context: context,
      builder: (_) => _CourseEditorDialog(
        course: course,
        viewModel: viewModel,
        palette: palette,
        initialColor: initialColor,
      ),
    );
  }

  Future<void> _pickAndUpload(String courseId) async {
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể mở bộ chọn tệp. Vui lòng thử lại.'),
        ),
      );
      return;
    }
    if (!mounted || picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    if (file.bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không đọc được tệp. Vui lòng chọn lại.')),
      );
      return;
    }
    await ref
        .read(libraryViewModelProvider.notifier)
        .uploadPdf(courseId: courseId, filename: file.name, bytes: file.bytes!);
  }

  Future<void> _deleteDocument(DocumentModel document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài liệu?'),
        content: Text('Tệp "${document.filename}" sẽ bị xóa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(libraryViewModelProvider.notifier)
          .deleteDocument(document.id);
    }
  }

  Future<void> _deleteCourse(CourseModel course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa môn học?'),
        content: Text('Môn "${course.name}" và tài liệu trong môn sẽ bị xóa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        await ref
            .read(libraryViewModelProvider.notifier)
            .deleteCourse(course.id) &&
        mounted) {
      context.pop();
    }
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.documentCount,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  final CourseModel course;
  final int documentCount;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final color =
        _parseCourseColor(course.colorHex) ??
        Theme.of(context).colorScheme.primary;
    return Card(
      child: ListTile(
        key: key,
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color,
          child: const Icon(Icons.menu_book_rounded),
        ),
        title: Text(course.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('$documentCount tài liệu'),
        trailing: PopupMenuButton<String>(
          tooltip: 'Tùy chọn môn học',
          onSelected: (action) {
            if (action == 'edit') onEdit();
            if (action == 'delete') onDelete();
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'edit', child: Text('Sửa')),
            PopupMenuItem(value: 'delete', child: Text('Xóa')),
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.onTap,
    required this.onDelete,
    required this.onRetry,
    this.courseName,
    super.key,
  });

  final DocumentModel document;
  final String? courseName;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        key: key,
        onTap: onTap,
        leading: const Icon(Icons.picture_as_pdf_outlined),
        title: Text(
          document.filename,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (courseName != null) Text(courseName!),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusBadge(status: document.status),
                if (document.status == DocumentStatus.failed &&
                    document.errorMessage?.isNotEmpty == true)
                  Text(
                    document.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          ],
        ),
        isThreeLine: courseName != null,
        trailing: PopupMenuButton<String>(
          tooltip: 'Tùy chọn tài liệu',
          onSelected: (action) {
            if (action == 'retry') onRetry();
            if (action == 'delete') onDelete();
          },
          itemBuilder: (context) => [
            if (document.status.isProcessing ||
                document.status == DocumentStatus.failed)
              const PopupMenuItem(value: 'retry', child: Text('Kiểm tra lại')),
            const PopupMenuItem(value: 'delete', child: Text('Xóa')),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final DocumentStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (status) {
      DocumentStatus.uploaded => ('Đã tải lên', scheme.secondary),
      DocumentStatus.processing => ('Đang xử lý', scheme.tertiary),
      DocumentStatus.ready => ('Sẵn sàng', scheme.primary),
      DocumentStatus.failed => ('Thất bại', scheme.error),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _DocumentFilters extends StatelessWidget {
  const _DocumentFilters({required this.selected, required this.onSelected});

  final LibraryDocumentFilter selected;
  final ValueChanged<LibraryDocumentFilter> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final entry in const [
        (LibraryDocumentFilter.all, 'Tất cả'),
        (LibraryDocumentFilter.processing, 'Đang xử lý'),
        (LibraryDocumentFilter.ready, 'Sẵn sàng'),
        (LibraryDocumentFilter.failed, 'Thất bại'),
      ])
        FilterChip(
          label: Text(entry.$2),
          selected: selected == entry.$1,
          onSelected: (_) => onSelected(entry.$1),
        ),
    ],
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      TextButton.icon(
        onPressed: onAction,
        icon: const Icon(Icons.add_rounded),
        label: Text(actionLabel),
      ),
    ],
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
    child: Column(
      children: [
        Icon(
          icon,
          size: 40,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _LoadingMessage extends StatelessWidget {
  const _LoadingMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
    child: Column(
      children: [
        Icon(
          Icons.hourglass_empty_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _RetryError extends StatelessWidget {
  const _RetryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.errorContainer,
    child: ListTile(
      leading: Icon(
        Icons.error_outline_rounded,
        color: Theme.of(context).colorScheme.onErrorContainer,
      ),
      title: Text(message),
      trailing: IconButton(
        tooltip: 'Thử lại',
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ),
  );
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_outlined),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
}

Color? _parseCourseColor(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final normalized = hex.replaceFirst('#', '');
  final value = int.tryParse(normalized, radix: 16);
  if (value == null) return null;
  if (normalized.length == 6) return Color(0xff000000 | value);
  if (normalized.length == 8) return Color(value);
  return null;
}

class _CourseColorOption {
  const _CourseColorOption({required this.color, required this.label});

  final Color color;
  final String label;
}

List<_CourseColorOption> _coursePalette(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final semantic = SmartStudySemanticColors.of(context);
  return [
    _CourseColorOption(color: scheme.primary, label: 'Xanh dương'),
    _CourseColorOption(color: semantic.onSuccessContainer, label: 'Xanh lá'),
    _CourseColorOption(
      color: semantic.onAccentPurpleContainer,
      label: 'Tím',
    ),
    _CourseColorOption(color: semantic.onWarningContainer, label: 'Hổ phách'),
    _CourseColorOption(color: semantic.onErrorContainer, label: 'Đỏ'),
  ];
}

String _colorHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

class _CourseEditorDialog extends StatefulWidget {
  const _CourseEditorDialog({
    required this.viewModel,
    required this.palette,
    required this.initialColor,
    this.course,
  });

  final CourseModel? course;
  final LibraryViewModel viewModel;
  final List<_CourseColorOption> palette;
  final Color initialColor;

  @override
  State<_CourseEditorDialog> createState() => _CourseEditorDialogState();
}

class _CourseEditorDialogState extends State<_CourseEditorDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late Color _selectedColor;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.course?.name ?? '');
    _descriptionController = TextEditingController(
      text: widget.course?.description ?? '',
    );
    _selectedColor = widget.initialColor;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String get _selectedColorLabel {
    for (final option in widget.palette) {
      if (option.color.toARGB32() == _selectedColor.toARGB32()) {
        return option.label;
      }
    }
    return 'Màu tùy chỉnh';
  }

  Future<void> _submit() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    final saved = await widget.viewModel.saveCourse(
      courseId: widget.course?.id,
      name: _nameController.text,
      description: _descriptionController.text,
      colorHex: _colorHex(_selectedColor),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCreating = widget.course == null;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(isCreating ? 'Tạo môn học' : 'Sửa môn học'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                maxLength: 255,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Tên môn học',
                  hintText: 'VD: Cấu trúc dữ liệu & Giải thuật',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Vui lòng nhập tên môn học.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _descriptionController,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Mô tả',
                  hintText: 'Ghi chú ngắn về giảng viên, học kỳ...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Text(
                    'Màu môn học',
                    style: textTheme.labelLarge,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _selectedColorLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (var i = 0; i < widget.palette.length; i++)
                    _buildColorSwatch(
                      context,
                      option: widget.palette[i],
                      index: i,
                      colorScheme: colorScheme,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(64, AppSpacing.minTouchTarget),
          ),
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        const SizedBox(width: AppSpacing.sm),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(88, AppSpacing.minTouchTarget),
          ),
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.onPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(isCreating ? 'Đang tạo...' : 'Đang lưu...'),
                  ],
                )
              : Text(isCreating ? 'Tạo' : 'Lưu'),
        ),
      ],
    );
  }

  Widget _buildColorSwatch(
    BuildContext context, {
    required _CourseColorOption option,
    required int index,
    required ColorScheme colorScheme,
  }) {
    final isSelected = option.color.toARGB32() == _selectedColor.toARGB32();
    final checkColor =
        ThemeData.estimateBrightnessForColor(option.color) == Brightness.dark
        ? colorScheme.onPrimary
        : colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Chọn màu ${option.label}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('course_color_$index'),
          onTap: _isSaving
              ? null
              : () => setState(() => _selectedColor = option.color),
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AppSpacing.minTouchTarget,
            height: AppSpacing.minTouchTarget,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 36,
                height: 36,
                padding: EdgeInsets.all(isSelected ? 2 : 0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: isSelected
                      ? Border.all(color: option.color, width: 2.5)
                      : null,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: option.color,
                    shape: BoxShape.circle,
                  ),
                  child: isSelected
                      ? Icon(Icons.check_rounded, size: 18, color: checkColor)
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
