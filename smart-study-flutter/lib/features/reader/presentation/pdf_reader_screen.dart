import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../quiz/navigation/quiz_routes.dart';
import '../../tutor/navigation/tutor_routes.dart';
import 'pdf_highlight_helper.dart';
import 'pdf_reader_view_model.dart';

class PdfReaderScreen extends ConsumerStatefulWidget {
  const PdfReaderScreen({
    required this.documentId,
    this.initialPage = 1,
    this.excerpt,
    this.chunkId,
    super.key,
  });

  final String documentId;
  final int initialPage;
  final String? excerpt;
  final String? chunkId;

  @override
  ConsumerState<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends ConsumerState<PdfReaderScreen> {
  late final PdfViewerController _controller;
  late final PdfReaderRequest _request;

  List<PdfTextSearchResult> _highlightResults = const <PdfTextSearchResult>[];
  int _highlightTargetPage = 1;
  String? _activeHighlightKey;
  int _highlightGeneration = 0;

  @override
  void initState() {
    super.initState();
    _controller = PdfViewerController();
    _request = PdfReaderRequest(
      documentId: widget.documentId,
      page: widget.initialPage,
      excerpt: widget.excerpt,
      chunkId: widget.chunkId,
    );
  }

  Future<void> _highlightExcerptOnPage(
    PdfDocument document,
    PdfViewerController controller, {
    required int targetPage,
    required String? excerpt,
    required String documentKey,
  }) async {
    if (excerpt == null || excerpt.trim().isEmpty) return;
    if (targetPage < 1 || targetPage > document.pages.length) return;

    final nextKey = '$documentKey:$targetPage';
    if (_activeHighlightKey == nextKey && _highlightResults.isNotEmpty) {
      return;
    }
    _activeHighlightKey = nextKey;
    final generation = ++_highlightGeneration;
    _highlightResults = const <PdfTextSearchResult>[];
    _highlightTargetPage = targetPage;

    try {
      final page = document.pages[targetPage - 1];
      final loadedPage = page.isLoaded ? page : await page.waitForLoaded();
      if (!mounted ||
          generation != _highlightGeneration ||
          loadedPage == null) {
        return;
      }

      final pageText = await PdfPageTextCache.forDocument(
        document,
      ).load(loadedPage);
      if (!mounted || generation != _highlightGeneration) {
        return;
      }

      final spans = findPdfHighlightSpans(pageText.fullText, excerpt);
      if (spans.isEmpty) return;

      final results = spans
          .map(
            (span) => PdfTextSearchResult.fromRange(
              PdfPageTextRange(
                pageText: pageText,
                start: span.start,
                end: span.end,
              ),
              contextLength: 0,
            ),
          )
          .toList(growable: false);

      _highlightResults = results;
      _highlightTargetPage = targetPage;
      controller.invalidate();

      if (controller.isReady) {
        await controller.ensureVisible(
          controller.calcRectForRectInsidePage(
            pageNumber: targetPage,
            rect: results.first.bounds,
          ),
          margin: 50,
        );
      }
    } catch (_) {
      // Fall back gracefully to _CitationBanner if text extraction fails.
    }
  }

  void _paintHighlights(Canvas canvas, Rect pageRect, PdfPage page) {
    if (page.pageNumber != _highlightTargetPage || _highlightResults.isEmpty) {
      return;
    }
    final paint = Paint()..color = Colors.amber.withValues(alpha: 0.42);
    for (final result in _highlightResults) {
      for (final pdfRect in result.rects) {
        final rect = pdfRect
            .toRect(page: page, scaledPageSize: pageRect.size)
            .translate(pageRect.left, pageRect.top);
        canvas.drawRect(rect, paint);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pdfReaderViewModelProvider(_request));
    final viewModel = ref.read(pdfReaderViewModelProvider(_request).notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          state.document?.filename ?? 'Đọc tài liệu',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              if (state.highlightExcerpt?.trim().isNotEmpty == true) ...[
                _CitationBanner(
                  excerpt: state.highlightExcerpt!,
                  page: state.currentPage,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (state.file != null) ...[
                _PageControls(
                  currentPage: state.currentPage,
                  totalPages: state.totalPages,
                  onFirst: () => _goToPage(viewModel, state, 1),
                  onPrevious: () =>
                      _goToPage(viewModel, state, state.currentPage - 1),
                  onNext: () =>
                      _goToPage(viewModel, state, state.currentPage + 1),
                  onLast: () => _goToPage(viewModel, state, state.totalPages),
                  onZoomOut: () => _zoomInDirection(zoomIn: false),
                  onZoomIn: () => _zoomInDirection(zoomIn: true),
                ),
                if (state.isPreviewMode) ...[
                  const SizedBox(height: AppSpacing.xs),
                  _PreviewModeBar(
                    currentPage: state.currentPage,
                    totalPages: state.totalPages,
                    isLoadingFull: state.isLoadingFullDocument,
                    onLoadFull: () => unawaited(viewModel.loadFullDocument()),
                  ),
                ],
                if (state.error != null && state.file != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    state.error!.message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
              ],
              Expanded(child: _buildReaderBody(state, viewModel)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _ReaderActions(
        enabled: state.document?.courseId.isNotEmpty == true,
        onAskAi: () => _openTutor(state, 'ask'),
        onSummarize: () => _openTutor(state, 'summary'),
        onCreateQuiz: () => _openQuiz(state),
      ),
    );
  }

  Widget _buildReaderBody(PdfReaderState state, PdfReaderViewModel viewModel) {
    final file = state.file;
    if (file != null) {
      final viewerKey = '${file.path}:${state.isPreviewMode}';
      final viewerInitialPage = state.isPreviewMode ? 1 : state.currentPage;

      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: PdfViewer.file(
          file.path,
          key: ValueKey<String>(viewerKey),
          controller: _controller,
          initialPageNumber: viewerInitialPage,
          params: PdfViewerParams(
            pagePaintCallbacks: [_paintHighlights],
            onViewerReady: (document, controller) {
              viewModel.onDocumentReady(document.pages.length);
              unawaited(
                _highlightExcerptOnPage(
                  document,
                  controller,
                  targetPage: viewerInitialPage,
                  excerpt: state.effectiveHighlightText,
                  documentKey: viewerKey,
                ),
              );
            },
            onPageChanged: (page) {
              if (!state.isPreviewMode && page != null) {
                viewModel.setCurrentPage(page);
              }
            },
          ),
        ),
      );
    }
    if (state.isLoading) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Đang tải PDF'),
      );
    }
    final error = state.error;
    if (error != null) {
      return ErrorRetryView(message: error.message, onRetry: viewModel.retry);
    }
    return const EmptyStateView(
      icon: Icons.picture_as_pdf_outlined,
      title: 'Không có PDF',
      description: 'Tài liệu này chưa có tệp PDF để mở.',
    );
  }

  void _goToPage(
    PdfReaderViewModel viewModel,
    PdfReaderState state,
    int page,
  ) {
    if (state.isPreviewMode) {
      unawaited(viewModel.loadFullDocument(targetPage: page));
      return;
    }
    final target = viewModel.setCurrentPage(page);
    if (_controller.isReady) {
      unawaited(_controller.goToPage(pageNumber: target));
    }
  }

  void _zoomInDirection({required bool zoomIn}) {
    if (!_controller.isReady) return;
    unawaited(zoomIn ? _controller.zoomUp() : _controller.zoomDown());
  }

  void _openTutor(PdfReaderState state, String action) {
    final document = state.document;
    if (document == null) return;
    final prompt = action == 'summary'
        ? 'Hãy tóm tắt tài liệu này, tập trung vào trang ${state.currentPage}.'
        : 'Hãy giúp tôi hiểu nội dung quan trọng ở trang ${state.currentPage} '
              'của tài liệu này.';
    unawaited(
      context.push<void>(
        TutorRoutes.newChatPath(
          courseId: document.courseId,
          documentIds: [document.id],
          prompt: prompt,
        ),
      ),
    );
  }

  void _openQuiz(PdfReaderState state) {
    final document = state.document;
    if (document == null) return;
    context.go(
      QuizRoutes.hubWithParams(
        courseId: document.courseId,
        documentId: document.id,
        page: state.currentPage,
      ),
    );
  }
}

class _CitationBanner extends StatelessWidget {
  const _CitationBanner({required this.excerpt, required this.page});

  final String excerpt;
  final int page;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SmartStudyCard(
      backgroundColor: scheme.primaryContainer,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.format_quote_rounded, color: scheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trích dẫn • Trang $page',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  excerpt,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewModeBar extends StatelessWidget {
  const _PreviewModeBar({
    required this.currentPage,
    required this.totalPages,
    required this.isLoadingFull,
    required this.onLoadFull,
  });

  final int currentPage;
  final int totalPages;
  final bool isLoadingFull;
  final VoidCallback onLoadFull;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pageText = totalPages > 0
        ? 'Xem nhanh trang $currentPage / $totalPages'
        : 'Xem nhanh trang $currentPage';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          Icon(Icons.bolt_rounded, size: AppIconSize.sm, color: scheme.primary),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              pageText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          TextButton(
            key: const ValueKey('pdf_load_full_document'),
            onPressed: isLoadingFull ? null : onLoadFull,
            child: isLoadingFull
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Xem toàn bộ'),
          ),
        ],
      ),
    );
  }
}

class _PageControls extends StatelessWidget {
  const _PageControls({
    required this.currentPage,
    required this.totalPages,
    required this.onFirst,
    required this.onPrevious,
    required this.onNext,
    required this.onLast,
    required this.onZoomOut,
    required this.onZoomIn,
  });

  final int currentPage;
  final int totalPages;
  final VoidCallback onFirst;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onLast;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;

  @override
  Widget build(BuildContext context) {
    final canNavigate = totalPages > 0;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('pdf_first_page'),
          tooltip: 'Trang đầu',
          onPressed: canNavigate ? onFirst : null,
          icon: const Icon(Icons.first_page_rounded),
        ),
        IconButton(
          key: const ValueKey('pdf_previous_page'),
          tooltip: 'Trang trước',
          onPressed: canNavigate ? onPrevious : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            '$currentPage / ${totalPages == 0 ? '…' : totalPages}',
            key: const ValueKey('pdf_page_counter'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
        IconButton(
          key: const ValueKey('pdf_next_page'),
          tooltip: 'Trang tiếp',
          onPressed: canNavigate ? onNext : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        IconButton(
          key: const ValueKey('pdf_last_page'),
          tooltip: 'Trang cuối',
          onPressed: canNavigate ? onLast : null,
          icon: const Icon(Icons.last_page_rounded),
        ),
        const VerticalDivider(width: 1),
        IconButton(
          key: const ValueKey('pdf_zoom_out'),
          tooltip: 'Thu nhỏ',
          onPressed: onZoomOut,
          icon: const Icon(Icons.remove_rounded),
        ),
        IconButton(
          key: const ValueKey('pdf_zoom_in'),
          tooltip: 'Phóng to',
          onPressed: onZoomIn,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

class _ReaderActions extends StatelessWidget {
  const _ReaderActions({
    required this.enabled,
    required this.onAskAi,
    required this.onSummarize,
    required this.onCreateQuiz,
  });

  final bool enabled;
  final VoidCallback onAskAi;
  final VoidCallback onSummarize;
  final VoidCallback onCreateQuiz;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: _ReaderActionButton(
                key: const ValueKey('pdf_action_ask_ai'),
                label: 'Hỏi AI',
                icon: Icons.smart_toy_outlined,
                onPressed: enabled ? onAskAi : null,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: _ReaderActionButton(
                key: const ValueKey('pdf_action_summarize'),
                label: 'Tóm tắt',
                icon: Icons.summarize_outlined,
                onPressed: enabled ? onSummarize : null,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: _ReaderActionButton(
                key: const ValueKey('pdf_action_quiz'),
                label: 'Tạo Quiz',
                icon: Icons.quiz_outlined,
                onPressed: enabled ? onCreateQuiz : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderActionButton extends StatelessWidget {
  const _ReaderActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        minimumSize: const Size(0, AppSpacing.minTouchTarget),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: AppIconSize.sm),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
