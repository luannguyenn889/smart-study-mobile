import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/ai/ai_widgets.dart';
import '../../courses/navigation/library_routes.dart';
import '../data/models/citation_item.dart';
import '../data/tutor_repository.dart';
import 'ai_prep_demo_view_model.dart';

/// Màn Prototype Demo Sprint 1 của TV4 (kết nối ViewModel & one-shot events).
class AiPrepDemoScreen extends StatefulWidget {
  const AiPrepDemoScreen({
    super.key,
    this.repository,
    this.isDarkMode = false,
    this.onToggleThemeMode,
  });

  final TutorRepository? repository;
  final bool isDarkMode;
  final VoidCallback? onToggleThemeMode;

  @override
  State<AiPrepDemoScreen> createState() => _AiPrepDemoScreenState();
}

class _AiPrepDemoScreenState extends State<AiPrepDemoScreen> {
  late final AiPrepDemoViewModel _viewModel;
  StreamSubscription<AiPrepDemoEvent>? _eventSub;

  @override
  void initState() {
    super.initState();
    _viewModel = AiPrepDemoViewModel(repository: widget.repository);
    _eventSub = _viewModel.events.listen(_handleEvent);
    _viewModel.loadInitial();
  }

  void _handleEvent(AiPrepDemoEvent event) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    switch (event) {
      case CitationPageOpenedEvent(:final record):
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Đã chuyển tới ${record.documentName} • Trang ${record.page}',
            ),
          ),
        );
      case ShowFeedbackMessageEvent(:final message):
        messenger.showSnackBar(
          SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
        );
    }
  }

  Future<void> _openPickerSheet() async {
    final current = _viewModel.state;
    final selection = await showCourseDocumentPickerSheet(
      context,
      courses: current.courses,
      documents: current.documents,
      initialCourseId: current.selectedCourseId,
      initialDocumentIds: current.selectedDocumentIds,
    );
    if (selection != null && mounted) {
      await _viewModel.applySelection(selection);
    }
  }

  void _openCitationSheet(CitationItem citation) {
    showCitationBottomSheet(
      context,
      citation: citation,
      onOpenPage: (documentId, page, excerpt) {
        _viewModel.onOpenCitationPage(citation);
        Navigator.of(context).pop();
        unawaited(
          context.push<void>(
            LibraryRoutes.readerLocation(
              documentId: documentId,
              page: page,
              excerpt: excerpt,
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        return AiPrepDemoView(
          uiState: _viewModel.state,
          isDarkMode: widget.isDarkMode,
          onToggleThemeMode: widget.onToggleThemeMode,
          onOpenPicker: _openPickerSheet,
          onSelectScenario: _viewModel.setScenario,
          onRetry: _viewModel.reloadSampleResponse,
          onTapCitation: _openCitationSheet,
        );
      },
    );
  }
}

/// Widget trình bày thuần stateless (chỉ nhận `uiState` + callbacks).
///
/// Phỏng theo phong cách Clean Academic Material 3 (`04-ai-tutor-chat.png`).
/// 100% sử dụng `Theme.of(context)` — không hardcode màu hex trong `features/`.
class AiPrepDemoView extends StatelessWidget {
  const AiPrepDemoView({
    super.key,
    required this.uiState,
    required this.onOpenPicker,
    required this.onSelectScenario,
    required this.onRetry,
    required this.onTapCitation,
    this.isDarkMode = false,
    this.onToggleThemeMode,
  });

  final AiPrepDemoUiState uiState;
  final bool isDarkMode;
  final VoidCallback? onToggleThemeMode;
  final VoidCallback onOpenPicker;
  final ValueChanged<DemoScenario> onSelectScenario;
  final VoidCallback onRetry;
  final ValueChanged<CitationItem> onTapCitation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = AiSemanticColors.of(context);
    final selectedCourse = uiState.selectedCourse;
    final effectiveDocs = uiState.effectiveSelectedDocuments;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colorScheme.outlineVariant),
        ),
        titleSpacing: 16,
        title: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: colorScheme.primary,
                  size: 20,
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
                    'AI Gia sư • Demo S1',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Môn học: ${selectedCourse?.name ?? 'Chưa chọn'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: semanticColors.onSuccessContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (onToggleThemeMode != null)
            IconButton(
              key: const ValueKey('toggle_theme_button'),
              tooltip: isDarkMode ? 'Chuyển nền sáng' : 'Chuyển nền tối',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onToggleThemeMode,
              icon: Icon(
                isDarkMode
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_outlined,
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            _SelectedContextCard(
              courseName: selectedCourse?.name ?? 'Chưa chọn môn',
              selectedDocs: effectiveDocs,
              onOpenPicker: onOpenPicker,
            ),
            const SizedBox(height: 12),
            _ScenarioSelectorBar(
              selected: uiState.scenario,
              onSelected: onSelectScenario,
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(6),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                    ),
                  ),
                  child: Text(
                    uiState.sampleQuestion,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onPrimary,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _AiResponseSection(
              uiState: uiState,
              onRetry: onRetry,
              onTapCitation: onTapCitation,
            ),
            const SizedBox(height: 16),
            _CallbackProofCard(record: uiState.lastOpenedCitation),
          ],
        ),
      ),
    );
  }
}

class _SelectedContextCard extends StatelessWidget {
  const _SelectedContextCard({
    required this.courseName,
    required this.selectedDocs,
    required this.onOpenPicker,
  });

  final String courseName;
  final List<SelectableDocument> selectedDocs;
  final VoidCallback onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final docSummary = selectedDocs.isEmpty
        ? 'Chưa có tài liệu READY'
        : selectedDocs.length == 1
        ? selectedDocs.first.filename
        : '${selectedDocs.length} tài liệu PDF đã sẵn sàng';

    return Material(
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.folder_copy_outlined,
                      color: colorScheme.primary,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        docSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                key: const ValueKey('open_document_picker_button'),
                onPressed: onOpenPicker,
                icon: const ExcludeSemantics(
                  child: Icon(Icons.tune_rounded, size: 18),
                ),
                label: const Text('Chọn PDF'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScenarioSelectorBar extends StatelessWidget {
  const _ScenarioSelectorBar({
    required this.selected,
    required this.onSelected,
  });

  final DemoScenario selected;
  final ValueChanged<DemoScenario> onSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Trạng thái dữ liệu mẫu',
          style: textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final scenario in DemoScenario.values)
              ChoiceChip(
                key: ValueKey('scenario_${scenario.name}'),
                selected: scenario == selected,
                showCheckmark: false,
                label: Text(scenario.label),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                onSelected: (_) => onSelected(scenario),
              ),
          ],
        ),
      ],
    );
  }
}

class _AiResponseSection extends StatelessWidget {
  const _AiResponseSection({
    required this.uiState,
    required this.onRetry,
    required this.onTapCitation,
  });

  final AiPrepDemoUiState uiState;
  final VoidCallback onRetry;
  final ValueChanged<CitationItem> onTapCitation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = AiSemanticColors.of(context);

    if (uiState.isLoading) {
      return Material(
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Đang truy xuất đoạn trích từ giáo trình...',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (uiState.errorMessage != null) {
      return Material(
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: semanticColors.onErrorContainer),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.cloud_off_rounded,
                      color: semanticColors.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Không thể tải phản hồi AI',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: semanticColors.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(uiState.errorMessage!, style: textTheme.bodyMedium),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const ValueKey('demo_retry_button'),
                  onPressed: onRetry,
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.refresh_rounded),
                  ),
                  label: const Text('Thử lại'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final response = uiState.response;
    if (response == null) return const SizedBox.shrink();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: colorScheme.primary,
              size: 16,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Material(
            color: colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (response.fallback) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: semanticColors.warningContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: semanticColors.onWarningContainer,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Chế độ dự phòng: chỉ hiển thị đoạn trích tìm được.',
                              style: textTheme.labelSmall?.copyWith(
                                color: semanticColors.onWarningContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    response.answer,
                    style: textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (response.citations.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Nguồn trích dẫn (${response.citations.length})',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < response.citations.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      CitationChip(
                        key: ValueKey(response.citations[i].chunkId),
                        citation: response.citations[i],
                        showDirectSourceSubtitle: i == 0,
                        onTap: () => onTapCitation(response.citations[i]),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Câu trả lời AI chỉ mang tính tham khảo — hãy bấm vào '
                    'nguồn để đối chiếu trang gốc.',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CallbackProofCard extends StatelessWidget {
  const _CallbackProofCard({required this.record});

  final OpenedCitationRecord? record;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = AiSemanticColors.of(context);

    return Material(
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    record == null
                        ? Icons.touch_app_outlined
                        : Icons.task_alt_rounded,
                    size: 20,
                    color: record == null
                        ? colorScheme.primary
                        : semanticColors.onSuccessContainer,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kiểm chứng callback mở trang PDF (S1)',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (record == null)
              Text(
                'Bấm vào một nguồn trích dẫn phía trên rồi chọn "Mở trang trong '
                'PDF" để kiểm tra documentId, số trang và đoạn trích được '
                'chuyển đi.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'document_id: ${record!.documentId}',
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tệp: ${record!.documentName} • Trang: ${record!.page}',
                style: textTheme.bodySmall?.copyWith(
                  color: semanticColors.onSuccessContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Đoạn trích: "${record!.excerpt}"',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Sprint 2 sẽ nối trực tiếp callback này tới PdfReaderScreen của TV3.',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
