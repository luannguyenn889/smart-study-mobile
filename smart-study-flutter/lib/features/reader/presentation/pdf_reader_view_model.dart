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
  });

  final String documentId;
  final int page;
  final String? excerpt;

  @override
  bool operator ==(Object other) =>
      other is PdfReaderRequest &&
      other.documentId == documentId &&
      other.page == page &&
      other.excerpt == excerpt;

  @override
  int get hashCode => Object.hash(documentId, page, excerpt);
}

@immutable
class PdfReaderState {
  const PdfReaderState({
    required this.currentPage,
    required this.totalPages,
    required this.highlightExcerpt,
    required this.isLoading,
    this.document,
    this.file,
    this.error,
  });

  const PdfReaderState.initial({required int page, String? excerpt})
    : currentPage = page < 1 ? 1 : page,
      totalPages = 0,
      highlightExcerpt = excerpt,
      isLoading = true,
      document = null,
      file = null,
      error = null;

  final int currentPage;
  final int totalPages;
  final String? highlightExcerpt;
  final bool isLoading;
  final DocumentModel? document;
  final File? file;
  final AppError? error;

  PdfReaderState copyWith({
    int? currentPage,
    int? totalPages,
    bool? isLoading,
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
      isLoading: isLoading ?? this.isLoading,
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
    state = state.copyWith(
      totalPages: totalPages,
      currentPage: state.currentPage.clamp(1, totalPages).toInt(),
      isLoading: false,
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

    state = state.copyWith(
      document: document,
      totalPages: document.pageCount > 0 ? document.pageCount : 0,
      currentPage: document.pageCount > 0
          ? _request.page.clamp(1, document.pageCount).toInt()
          : (_request.page < 1 ? 1 : _request.page),
    );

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
      state = state.copyWith(isLoading: false, error: result.errorOrNull);
      return;
    }
    state = state.copyWith(file: file, isLoading: false);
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
