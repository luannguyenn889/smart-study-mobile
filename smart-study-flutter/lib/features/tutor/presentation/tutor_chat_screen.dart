import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../../core/widgets/ai/ai_widgets.dart';
import '../data/models/chat_models.dart';
import '../data/models/citation_item.dart';
import 'tutor_chat_view_model.dart';

/// Callback nối sang `PdfReaderScreen` của TV3 khi bàn giao route Reader.
typedef OnNavigateToPdfReader = void Function(
  BuildContext context,
  String documentId,
  int page,
  String excerpt, {
  String? chunkId,
});

/// Màn hỏi đáp AI Gia sư (kết nối Riverpod ViewModel + one-shot events).
class TutorChatScreen extends ConsumerStatefulWidget {
  const TutorChatScreen({
    super.key,
    this.sessionId,
    this.courseId,
    this.documentIds = const [],
    this.initialPrompt,
    this.onNavigateToPdfReader,
  });

  final String? sessionId;
  final String? courseId;
  final List<String> documentIds;
  final String? initialPrompt;
  final OnNavigateToPdfReader? onNavigateToPdfReader;

  @override
  ConsumerState<TutorChatScreen> createState() => _TutorChatScreenState();
}

class _TutorChatScreenState extends ConsumerState<TutorChatScreen> {
  static const double _scrollToBottomThreshold = 120;

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  StreamSubscription<TutorChatEvent>? _eventSub;
  bool _showScrollToBottom = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollChanged);
    Future.microtask(() {
      if (!mounted) return;
      final vm = ref.read(tutorChatViewModelProvider);
      _eventSub = vm.events.listen(_handleEvent);
      vm.initialize(
        sessionId: widget.sessionId,
        courseId: widget.courseId,
        documentIds: widget.documentIds,
        initialPrompt: widget.initialPrompt,
      );
    });
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final distanceFromBottom = position.maxScrollExtent - position.pixels;
    final shouldShow = distanceFromBottom > _scrollToBottomThreshold;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  void _handleEvent(TutorChatEvent event) {
    if (!mounted) return;
    switch (event) {
      case ShowTutorSnackBarEvent(:final message):
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(message),
            ),
          );
      case OpenPdfCitationEvent(
        :final documentId,
        :final page,
        :final excerpt,
        :final chunkId,
      ):
        final navigator = widget.onNavigateToPdfReader;
        if (navigator != null) {
          navigator(context, documentId, page, excerpt, chunkId: chunkId);
        } else {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  'Đang mở tài liệu ($documentId) • Trang $page (chờ nối PDF Reader TV3)',
                ),
              ),
            );
        }
    }
  }

  void _scrollToBottom({bool userInitiated = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: Duration(milliseconds: userInitiated ? 260 : 220),
          curve: Curves.easeOut,
        );
      }
      if (_showScrollToBottom && userInitiated) {
        setState(() => _showScrollToBottom = false);
      }
    });
  }

  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _inputController.clear();
    final vm = ref.read(tutorChatViewModelProvider);
    final future = vm.sendQuestion(trimmed);
    _scrollToBottom();
    await future;
    _scrollToBottom();
  }

  Future<void> _openDocumentPicker() async {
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
              final vm = consumerRef.watch(tutorChatViewModelProvider);
              return CourseDocumentPickerSheet(
                courses: vm.state.courses,
                documents: vm.state.documents,
                initialCourseId: vm.state.selectedCourseId,
                initialDocumentIds: vm.state.selectedDocumentIds,
                reindexingDocumentIds: vm.state.reindexingDocumentIds,
                onReindexDocument: (doc) => vm.reindexDocument(doc.id),
                onApply: (sel) => Navigator.of(sheetContext).pop(sel),
              );
            },
          ),
        );
      },
    );
    if (selection != null && mounted) {
      ref.read(tutorChatViewModelProvider).applyContextSelection(selection);
    }
  }

  void _openCitation(CitationItem citation) {
    final vm = ref.read(tutorChatViewModelProvider);
    showCitationBottomSheet(
      context,
      citation: citation,
      onOpenPage: (documentId, page, excerpt) => vm.openCitationPage(
        documentId: documentId,
        page: page,
        excerpt: excerpt,
        chunkId: citation.chunkId,
      ),
    );
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _scrollController.removeListener(_onScrollChanged);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(tutorChatViewModelProvider);
    return TutorChatView(
      uiState: vm.state,
      inputController: _inputController,
      scrollController: _scrollController,
      showScrollToBottom: _showScrollToBottom,
      onScrollToBottom: () => _scrollToBottom(userInitiated: true),
      onSend: _send,
      onOpenDocumentPicker: _openDocumentPicker,
      onTapCitation: _openCitation,
      onFeedback: vm.submitFeedback,
      onRetryLastFailed: vm.retryLastFailed,
    );
  }
}

/// Widget trình bày stateless cho màn AI Gia sư, tuân thủ `ui-ux-pro-max`.
class TutorChatView extends StatelessWidget {
  const TutorChatView({
    super.key,
    required this.uiState,
    required this.inputController,
    required this.onSend,
    required this.onOpenDocumentPicker,
    required this.onTapCitation,
    required this.onFeedback,
    required this.onRetryLastFailed,
    this.scrollController,
    this.showScrollToBottom = false,
    this.onScrollToBottom,
  });

  final TutorChatUiState uiState;
  final TextEditingController inputController;
  final ScrollController? scrollController;
  final bool showScrollToBottom;
  final VoidCallback? onScrollToBottom;
  final ValueChanged<String> onSend;
  final VoidCallback onOpenDocumentPicker;
  final ValueChanged<CitationItem> onTapCitation;
  final void Function(String messageId, ChatFeedbackType feedback) onFeedback;
  final VoidCallback onRetryLastFailed;

  static const List<String> _suggestions = [
    'Tóm tắt ý chính trong tài liệu',
    'Cho ví dụ minh họa ngắn gọn',
    'Tạo 3 câu hỏi ôn tập từ bài này',
  ];

  static const List<String> _followUpSuggestions = [
    'Giải thích dễ hiểu hơn',
    'Cho ví dụ thực tế',
    'Tạo 3 câu hỏi ôn tập',
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final courseName = uiState.selectedCourse?.name ?? 'Chưa chọn môn';
    final activeDocs = uiState.activeReadyDocuments;
    final isFilteredByDoc = uiState.selectedDocumentIds.isNotEmpty;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 19,
                  color: colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'AI Gia sư',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    courseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('chat_open_picker_button'),
            tooltip: 'Chọn môn học và tài liệu',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            onPressed: onOpenDocumentPicker,
            icon: const Icon(Icons.folder_copy_outlined),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _ActiveContextStrip(
              documents: activeDocs,
              isFilteredByDoc: isFilteredByDoc,
              hasCourse: uiState.selectedCourse != null,
              onTapChange: onOpenDocumentPicker,
            ),
            Expanded(
              child: Stack(
                children: [
                  _buildMessagesArea(context),
                  if (showScrollToBottom && onScrollToBottom != null)
                    Positioned(
                      right: AppSpacing.lg,
                      bottom: AppSpacing.md,
                      child: Semantics(
                        button: true,
                        label: 'Cuộn xuống tin nhắn mới nhất',
                        child: Material(
                          color: colorScheme.surface,
                          elevation: 3,
                          shadowColor:
                              colorScheme.shadow.withValues(alpha: 0.18),
                          shape: CircleBorder(
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const ValueKey('chat_scroll_to_bottom_button'),
                            onTap: onScrollToBottom,
                            child: SizedBox(
                              width: AppSpacing.minTouchTarget,
                              height: AppSpacing.minTouchTarget,
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (uiState.messages.isEmpty && !uiState.isLoadingHistory)
              _QuickSuggestionsBar(
                suggestions: _suggestions,
                onTap: onSend,
              ),
            _ChatComposerBar(
              controller: inputController,
              isSending: uiState.isSending,
              onSend: () => onSend(inputController.text),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessagesArea(BuildContext context) {
    if (uiState.isLoadingHistory) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: const [
          LoadingSkeleton(height: 60),
          SizedBox(height: AppSpacing.md),
          LoadingSkeleton(height: 120),
          SizedBox(height: AppSpacing.md),
          LoadingSkeleton(height: 60),
        ],
      );
    }

    if (uiState.messages.isEmpty && uiState.errorMessage == null) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          EmptyStateView(
            icon: Icons.auto_awesome_outlined,
            title: 'Bắt đầu hỏi AI theo giáo trình',
            description:
                'Đặt câu hỏi bằng tiếng Việt hoặc tiếng Anh. AI ưu tiên tìm trong PDF sẵn sàng và bổ sung giải thích dễ hiểu khi cần.',
            actionLabel: 'Chọn tài liệu PDF',
            onAction: onOpenDocumentPicker,
          ),
        ],
      );
    }

    final showFollowUps =
        uiState.messages.isNotEmpty &&
        !uiState.messages.last.isUser &&
        !uiState.isSending &&
        uiState.errorMessage == null;

    final extraCount =
        (uiState.isSending ? 1 : 0) +
        (uiState.errorMessage != null ? 1 : 0) +
        (showFollowUps ? 1 : 0);

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      itemCount: uiState.messages.length + extraCount,
      itemBuilder: (context, index) {
        if (index < uiState.messages.length) {
          final msg = uiState.messages[index];
          return Padding(
            key: ValueKey(msg.id),
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: msg.isUser
                ? _UserMessageBubble(content: msg.content)
                : _AssistantMessageCard(
                    message: msg,
                    isFallback: uiState.fallbackMessageIds.contains(msg.id),
                    isFeedbackPending:
                        uiState.pendingFeedbackMessageIds.contains(msg.id),
                    onTapCitation: onTapCitation,
                    onFeedback: (fb) => onFeedback(msg.id, fb),
                  ),
          );
        }

        final extraIndex = index - uiState.messages.length;
        if (uiState.isSending && extraIndex == 0) {
          return const Padding(
            key: ValueKey('chat_thinking_indicator'),
            padding: EdgeInsets.only(bottom: AppSpacing.md),
            child: _ThinkingBubble(),
          );
        }

        if (uiState.errorMessage != null) {
          return Padding(
            key: const ValueKey('chat_error_banner'),
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _InlineErrorRetryCard(
              message: uiState.errorMessage ?? 'Đã xảy ra lỗi.',
              onRetry: onRetryLastFailed,
            ),
          );
        }

        return _FollowUpChipsBar(
          key: const ValueKey('chat_followup_chips'),
          suggestions: _followUpSuggestions,
          onTap: onSend,
        );
      },
    );
  }
}

class _ActiveContextStrip extends StatelessWidget {
  const _ActiveContextStrip({
    required this.documents,
    required this.isFilteredByDoc,
    required this.hasCourse,
    required this.onTapChange,
  });

  final List<SelectableDocument> documents;
  final bool isFilteredByDoc;
  final bool hasCourse;
  final VoidCallback onTapChange;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = SmartStudySemanticColors.of(context);

    final hasDocs = documents.isNotEmpty;
    final statusIcon = hasDocs
        ? Icons.description_outlined
        : Icons.lightbulb_outline_rounded;
    final statusColor = hasDocs
        ? semanticColors.onSuccessContainer
        : colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: AppSpacing.lg),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(statusIcon, size: 15, color: statusColor),
                  ),
                  const SizedBox(width: 6),
                  if (!hasCourse)
                    Text(
                      'Chưa chọn môn học',
                      maxLines: 1,
                      softWrap: false,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  else if (!hasDocs)
                    Text(
                      'Chưa có PDF sẵn sàng • dùng kiến thức AI',
                      maxLines: 1,
                      softWrap: false,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  else if (!isFilteredByDoc)
                    Text(
                      'Ngữ cảnh: Toàn bộ môn (${documents.length} PDF)',
                      maxLines: 1,
                      softWrap: false,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    for (var i = 0; i < documents.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Semantics(
                        label: 'Đang dùng tài liệu ${documents[i].filename}',
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 168),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            documents[i].filename,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('chat_context_change_chip'),
            style: TextButton.styleFrom(
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: onTapChange,
            child: const Text('Đổi'),
          ),
        ],
      ),
    );
  }
}

class _UserMessageBubble extends StatelessWidget {
  const _UserMessageBubble({required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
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
            content,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onPrimary,
              height: 1.45,
            ),
          ),
        ),
      ),
    );
  }
}

class _AssistantMessageCard extends StatefulWidget {
  const _AssistantMessageCard({
    required this.message,
    required this.isFallback,
    required this.isFeedbackPending,
    required this.onTapCitation,
    required this.onFeedback,
  });

  final ChatMessageModel message;
  final bool isFallback;
  final bool isFeedbackPending;
  final ValueChanged<CitationItem> onTapCitation;
  final ValueChanged<ChatFeedbackType> onFeedback;

  @override
  State<_AssistantMessageCard> createState() => _AssistantMessageCardState();
}

class _AssistantMessageCardState extends State<_AssistantMessageCard> {
  static const int _initialVisibleCitations = 2;

  bool _citationsExpanded = false;
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyAnswer() async {
    await Clipboard.setData(ClipboardData(text: widget.message.content));
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã sao chép câu trả lời'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semanticColors = SmartStudySemanticColors.of(context);
    final message = widget.message;
    final citations = message.citations ?? const <CitationItem>[];
    final hasCitations = citations.isNotEmpty;
    final hasOverflowCitations = citations.length > _initialVisibleCitations;
    final visibleCount = _citationsExpanded || !hasOverflowCitations
        ? citations.length
        : _initialVisibleCitations;

    return Material(
      color: colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 15,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'AI Gia sư',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (hasCitations)
                        _SourceModeBadge(
                          key: ValueKey('src_pdf_${message.id}'),
                          icon: Icons.menu_book_rounded,
                          label: '${citations.length} nguồn PDF',
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                        )
                      else if (!widget.isFallback)
                        _SourceModeBadge(
                          key: ValueKey('src_ai_${message.id}'),
                          icon: Icons.lightbulb_outline_rounded,
                          label: 'Kiến thức chung AI',
                          backgroundColor: semanticColors.accentPurpleContainer,
                          foregroundColor:
                              semanticColors.onAccentPurpleContainer,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('copy_${message.id}'),
                  tooltip: _copied ? 'Đã sao chép' : 'Sao chép câu trả lời',
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTouchTarget,
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  onPressed: _copyAnswer,
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.content_copy_rounded,
                    size: 18,
                    color: _copied
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.xs,
                right: AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.isFallback) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: semanticColors.warningContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: AppIconSize.sm,
                              color: semanticColors.onWarningContainer,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Chế độ dự phòng: giữ lại đoạn trích tìm được.',
                              style: textTheme.labelSmall?.copyWith(
                                color: semanticColors.onWarningContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AiMarkdownBody(content: message.content),
                  if (hasCitations) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  Icons.menu_book_rounded,
                                  size: 15,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Nguồn trích dẫn (${citations.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          for (var i = 0; i < visibleCount; i++) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.sm),
                            CitationChip(
                              key: ValueKey(
                                'cit_${message.id}_${citations[i].chunkId}',
                              ),
                              citation: citations[i],
                              showDirectSourceSubtitle: i == 0,
                              onTap: () => widget.onTapCitation(citations[i]),
                            ),
                          ],
                          if (hasOverflowCitations) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                key: ValueKey('cit_toggle_${message.id}'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(
                                    AppSpacing.minTouchTarget,
                                    AppSpacing.minTouchTarget,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                  ),
                                ),
                                onPressed: () {
                                  setState(
                                    () => _citationsExpanded =
                                        !_citationsExpanded,
                                  );
                                },
                                icon: Icon(
                                  _citationsExpanded
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  _citationsExpanded
                                      ? 'Thu gọn nguồn'
                                      : 'Xem thêm ${citations.length - _initialVisibleCitations} nguồn khác',
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      _FeedbackIconButton(
                        buttonKey: ValueKey('fb_up_${message.id}'),
                        tooltip: 'Câu trả lời hữu ích',
                        isSelected:
                            message.feedback == ChatFeedbackType.helpful,
                        selectedColor: colorScheme.primary,
                        selectedContainerColor: colorScheme.primaryContainer,
                        icon: message.feedback == ChatFeedbackType.helpful
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        onPressed: widget.isFeedbackPending
                            ? null
                            : () =>
                                widget.onFeedback(ChatFeedbackType.helpful),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FeedbackIconButton(
                        buttonKey: ValueKey('fb_down_${message.id}'),
                        tooltip: 'Câu trả lời chưa hữu ích',
                        isSelected:
                            message.feedback == ChatFeedbackType.unhelpful,
                        selectedColor: semanticColors.onErrorContainer,
                        selectedContainerColor: semanticColors.errorContainer,
                        icon: message.feedback == ChatFeedbackType.unhelpful
                            ? Icons.thumb_down_rounded
                            : Icons.thumb_down_outlined,
                        onPressed: widget.isFeedbackPending
                            ? null
                            : () =>
                                widget.onFeedback(ChatFeedbackType.unhelpful),
                      ),
                    ],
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

class _SourceModeBadge extends StatelessWidget {
  const _SourceModeBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 12, color: foregroundColor),
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackIconButton extends StatelessWidget {
  const _FeedbackIconButton({
    required this.buttonKey,
    required this.tooltip,
    required this.isSelected,
    required this.selectedColor,
    required this.selectedContainerColor,
    required this.icon,
    required this.onPressed,
  });

  final Key buttonKey;
  final String tooltip;
  final bool isSelected;
  final Color selectedColor;
  final Color selectedContainerColor;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return IconButton(
      key: buttonKey,
      tooltip: tooltip,
      constraints: const BoxConstraints(
        minWidth: AppSpacing.minTouchTarget,
        minHeight: AppSpacing.minTouchTarget,
      ),
      style: IconButton.styleFrom(
        backgroundColor:
            isSelected ? selectedContainerColor : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 19,
        color: isSelected ? selectedColor : colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _ThinkingBubble extends StatefulWidget {
  const _ThinkingBubble();

  @override
  State<_ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<_ThinkingBubble> {
  static const List<String> _stages = [
    'Đang tìm đoạn liên quan trong giáo trình...',
    'Đang đối chiếu trang gốc...',
    'Đang soạn câu trả lời...',
  ];

  Timer? _stageTimer;
  int _stageIndex = 0;

  @override
  void initState() {
    super.initState();
    _stageTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (!mounted) return;
      if (_stageIndex < _stages.length - 1) {
        setState(() => _stageIndex += 1);
      }
    });
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final labelText = _stages[_stageIndex];

    return Material(
      color: colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: reduceMotion
                      ? Icon(
                          Icons.hourglass_top_rounded,
                          size: 16,
                          color: colorScheme.primary,
                        )
                      : const CircularProgressIndicator(strokeWidth: 2.2),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: reduceMotion
                        ? Text(
                            labelText,
                            style: textTheme.labelLarge?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          )
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            layoutBuilder: (currentChild, previousChildren) =>
                                Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                ...previousChildren,
                                if (currentChild != null) currentChild,
                              ],
                            ),
                            child: Text(
                              labelText,
                              key: ValueKey(_stageIndex),
                              style: textTheme.labelLarge?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const LoadingSkeleton(height: 12, borderRadius: 6),
            const SizedBox(height: AppSpacing.sm),
            const FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.85,
              child: LoadingSkeleton(height: 12, borderRadius: 6),
            ),
            const SizedBox(height: AppSpacing.sm),
            const FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.6,
              child: LoadingSkeleton(height: 12, borderRadius: 6),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineErrorRetryCard extends StatelessWidget {
  const _InlineErrorRetryCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final semanticColors = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: semanticColors.errorContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: textTheme.bodyMedium?.copyWith(
                color: semanticColors.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: AppSpacing.minTouchTarget,
              child: OutlinedButton.icon(
                key: const ValueKey('chat_retry_button'),
                onPressed: onRetry,
                icon: const ExcludeSemantics(child: Icon(Icons.refresh_rounded)),
                label: const Text('Thử lại'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickSuggestionsBar extends StatelessWidget {
  const _QuickSuggestionsBar({
    required this.suggestions,
    required this.onTap,
  });

  final List<String> suggestions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Gợi ý câu hỏi nhanh:',
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final suggestion in suggestions)
                ActionChip(
                  label: Text(suggestion),
                  onPressed: () => onTap(suggestion),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FollowUpChipsBar extends StatelessWidget {
  const _FollowUpChipsBar({
    super.key,
    required this.suggestions,
    required this.onTap,
  });

  final List<String> suggestions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSpacing.minTouchTarget,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final text = suggestions[index];
          return ActionChip(
            avatar: const ExcludeSemantics(
              child: Icon(Icons.subdirectory_arrow_right_rounded, size: 16),
            ),
            label: Text(text, maxLines: 1, softWrap: false),
            onPressed: () => onTap(text),
          );
        },
      ),
    );
  }
}

class _ChatComposerBar extends StatelessWidget {
  const _ChatComposerBar({
    required this.controller,
    required this.isSending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('chat_input_field'),
                  controller: controller,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (!isSending && controller.text.trim().isNotEmpty) {
                      onSend();
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Nhập câu hỏi của bạn...',
                    filled: true,
                    fillColor: colorScheme.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  final canSend = !isSending && value.text.trim().isNotEmpty;
                  return SizedBox(
                    width: AppSpacing.minTouchTarget,
                    height: AppSpacing.minTouchTarget,
                    child: IconButton.filled(
                      key: const ValueKey('chat_send_button'),
                      tooltip: isSending ? 'Đang gửi câu hỏi' : 'Gửi câu hỏi',
                      onPressed: canSend ? onSend : null,
                      icon: isSending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 20),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'AI có thể nhầm lẫn — hãy đối chiếu nguồn PDF khi có trích dẫn.',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }
}
