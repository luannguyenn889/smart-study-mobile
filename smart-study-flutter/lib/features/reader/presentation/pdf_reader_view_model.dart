import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/session_controller.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../data/pdf_reader_repository.dart';

@immutable
class PdfReaderRequest {
  const PdfReaderRequest({
    required this.documentId,
    this.page = 1,
    this.excerpt,
    this.chunkId,
  });

  final String documentId;
  final int page;
  final String? excerpt;
  final String? chunkId;

  @override
  bool operator ==(Object other) =>
      other is PdfReaderRequest &&
      other.documentId == documentId &&
      other.page == page &&
      other.excerpt == excerpt &&
      other.chunkId == chunkId;

  @override
  int get hashCode => Object.hash(documentId, page, excerpt, chunkId);
}

@immutable
class PdfReaderState {
  const PdfReaderState({
    required this.currentPage,
    required this.totalPages,
    required this.highlightExcerpt,
    required this.isLoading,
    this.highlightChunkContent,
    this.isPreviewMode = false,
    this.isLoadingFullDocument = false,
    this.document,
    this.file,
    this.error,
  });

  const PdfReaderState.initial({required int page, String? excerpt})
    : currentPage = page < 1 ? 1 : page,
      totalPages = 0,
      highlightExcerpt = excerpt,
      highlightChunkContent = null,
      isLoading = true,
      isPreviewMode = false,
      isLoadingFullDocument = false,
      document = null,
      file = null,
      error = null;

  final int currentPage;
  final int totalPages;
  final String? highlightExcerpt;
  final String? highlightChunkContent;
  final bool isLoading;
  final bool isPreviewMode;
  final bool isLoadingFullDocument;
  final DocumentModel? document;
  final File? file;
  final AppError? error;

  /// Full chunk text (~chunk_size chars) when available, otherwise fallback to excerpt.
  String? get effectiveHighlightText =>
      highlightChunkContent ?? highlightExcerpt;

  PdfReaderState copyWith({
    int? currentPage,
    int? totalPages,
    String? highlightChunkContent,
    bool? isLoading,
    bool? isPreviewMode,
    bool? isLoadingFullDocument,
    DocumentModel? document,
    bool clearDocument = false,
    File? file,
    bool clearFile = false,
    AppError? error,
    bool clearError = false,
  }) {
    return PdfReaderState(
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      highlightExcerpt: highlightExcerpt,
      highlightChunkContent:
          highlightChunkContent ?? this.highlightChunkContent,
      isLoading: isLoading ?? this.isLoading,
      isPreviewMode: isPreviewMode ?? this.isPreviewMode,
      isLoadingFullDocument:
          isLoadingFullDocument ?? this.isLoadingFullDocument,
      document: clearDocument ? null : (document ?? this.document),
      file: clearFile ? null : (file ?? this.file),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class PdfReaderViewModel
    extends AutoDisposeFamilyNotifier<PdfReaderState, PdfReaderRequest> {
  late PdfReaderRequest _request;
  String? _userId;
  int _sessionGeneration = -1;

  @override
  PdfReaderState build(PdfReaderRequest request) {
    _request = request;
    final session = ref.read(sessionControllerProvider);
    _userId = session.user?.id;
    _sessionGeneration = session.sessionGeneration;
    final initialState = PdfReaderState.initial(
      page: request.page,
      excerpt: request.excerpt,
    );

    if (!session.isAuthenticated || _userId == null || _userId!.isEmpty) {
      return initialState.copyWith(
        isLoading: false,
        error: const SessionChangedError(),
      );
    }
    unawaited(Future<void>.microtask(_load));
    return initialState;
  }

  Future<void> retry() => _load();

  int setCurrentPage(int page) {
    final boundedPage = state.totalPages > 0
        ? page.clamp(1, state.totalPages).toInt()
        : (page < 1 ? 1 : page);
    if (boundedPage != state.currentPage) {
      state = state.copyWith(currentPage: boundedPage);
    }
    return boundedPage;
  }

  void onDocumentReady(int totalPages) {
    if (totalPages < 1) {
      state = state.copyWith(
        isLoading: false,
        error: const InvalidPdfError(
          message: 'PDF không có trang để hiển thị.',
        ),
      );
      return;
    }
    if (state.isPreviewMode) {
      state = state.copyWith(
        totalPages: state.totalPages > 0 ? state.totalPages : totalPages,
        isLoading: false,
        clearError: true,
      );
      return;
    }
    state = state.copyWith(
      totalPages: totalPages,
      currentPage: state.currentPage.clamp(1, totalPages).toInt(),
      isLoading: false,
      clearError: true,
    );
  }

  Future<void> loadFullDocument({int? targetPage}) async {
    final userId = _userId;
    if (userId == null || !_sessionIsCurrent || state.isLoadingFullDocument) {
      return;
    }
    final desiredPage = targetPage ?? state.currentPage;
    state = state.copyWith(isLoadingFullDocument: true, clearError: true);

    final result = await ref
        .read(pdfReaderRepositoryProvider)
        .loadPdf(
          userId: userId,
          documentId: _request.documentId,
          isSessionCurrent: () => _sessionIsCurrent,
        );
    if (!_sessionIsCurrent) return;
    final file = result.dataOrNull;
    if (file == null) {
      state = state.copyWith(
        isLoadingFullDocument: false,
        error: result.errorOrNull,
      );
      return;
    }
    final clamped = state.totalPages > 0
        ? desiredPage.clamp(1, state.totalPages).toInt()
        : (desiredPage < 1 ? 1 : desiredPage);
    state = state.copyWith(
      file: file,
      isPreviewMode: false,
      isLoadingFullDocument: false,
      currentPage: clamped,
      clearError: true,
    );
  }

  Future<void> _load() async {
    final userId = _userId;
    if (userId == null || !_sessionIsCurrent) {
      state = state.copyWith(
        isLoading: false,
        error: const SessionChangedError(),
      );
      return;
    }

    state = state.copyWith(
      isLoading: true,
      isPreviewMode: false,
      isLoadingFullDocument: false,
      clearError: true,
      clearDocument: true,
      clearFile: true,
      totalPages: 0,
      currentPage: _request.page < 1 ? 1 : _request.page,
    );

    final documentRepository = ref.read(documentRepositoryProvider);
    var document = (await documentRepository.readCached(userId))
        .where((item) => item.id == _request.documentId)
        .firstOrNull;
    if (!_sessionIsCurrent) return;

    if (document == null) {
      final result = await documentRepository.refresh(userId);
      if (!_sessionIsCurrent) return;
      document = result.dataOrNull
          ?.where((item) => item.id == _request.documentId)
          .firstOrNull;
      if (document == null) {
        state = state.copyWith(
          isLoading: false,
          error:
              result.errorOrNull ??
              const NotFoundError(message: 'Không tìm thấy tài liệu PDF.'),
        );
        return;
      }
    }

    final targetPage = document.pageCount > 0
        ? _request.page.clamp(1, document.pageCount).toInt()
        : (_request.page < 1 ? 1 : _request.page);
    state = state.copyWith(
      document: document,
      totalPages: document.pageCount > 0 ? document.pageCount : 0,
      currentPage: targetPage,
    );

    final preferSinglePagePreview =
        _request.excerpt?.trim().isNotEmpty == true ||
        _request.chunkId?.trim().isNotEmpty == true;
    final readerRepository = ref.read(pdfReaderRepositoryProvider);
    final chunkFuture = _request.chunkId?.trim().isNotEmpty == true
        ? readerRepository.loadChunkContent(
            documentId: _request.documentId,
            chunkId: _request.chunkId!.trim(),
          )
        : Future<String?>.value(null);

    if (preferSinglePagePreview) {
      final previewResult = await readerRepository.loadPdfPage(
        userId: userId,
        documentId: _request.documentId,
        page: targetPage,
        isSessionCurrent: () => _sessionIsCurrent,
      );
      if (!_sessionIsCurrent) return;
      final loaded = previewResult.dataOrNull;
      if (loaded != null) {
        final fullChunkText = await chunkFuture;
        if (!_sessionIsCurrent) return;
        state = state.copyWith(
          file: loaded.file,
          highlightChunkContent: fullChunkText,
          isPreviewMode: loaded.isSinglePagePreview,
          isLoading: false,
        );
        return;
      }
      // Fall back to full PDF if single-page preview endpoint is unavailable
      // (e.g., older backend) instead of failing immediately.
      if (previewResult.errorOrNull is UnauthorizedError ||
          previewResult.errorOrNull is SessionChangedError) {
        state = state.copyWith(
          isLoading: false,
          error: previewResult.errorOrNull,
        );
        return;
      }
    }

    final result = await readerRepository.loadPdf(
      userId: userId,
      documentId: _request.documentId,
      isSessionCurrent: () => _sessionIsCurrent,
    );
    if (!_sessionIsCurrent) return;
    final file = result.dataOrNull;
    if (file == null) {
      state = state.copyWith(isLoading: false, error: result.errorOrNull);
      return;
    }
    final fullChunkText = await chunkFuture;
    if (!_sessionIsCurrent) return;
    state = state.copyWith(
      file: file,
      highlightChunkContent: fullChunkText,
      isPreviewMode: false,
      isLoading: false,
    );
  }

  bool get _sessionIsCurrent {
    final session = ref.read(sessionControllerProvider);
    return session.isAuthenticated &&
        session.user?.id == _userId &&
        session.sessionGeneration == _sessionGeneration;
  }
}

final pdfReaderViewModelProvider = NotifierProvider.autoDispose
    .family<PdfReaderViewModel, PdfReaderState, PdfReaderRequest>(
      PdfReaderViewModel.new,
    );
