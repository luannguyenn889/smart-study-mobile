import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/reader/data/pdf_reader_repository.dart';
import 'package:smart_study_flutter/features/reader/presentation/pdf_reader_view_model.dart';

import '../../helpers/fakes.dart';
import '../../helpers/pdf_reader_fakes.dart';

Future<void> _allowLoadToFinish() =>
    Future<void>.delayed(const Duration(milliseconds: 1));

ProviderContainer _container({
  required FakeDocumentRepository documents,
  required FakePdfReaderRepository pdfs,
}) {
  return ProviderContainer(
    overrides: [
      userDataCleanerProvider.overrideWithValue(FakeUserDataCleaner()),
      documentRepositoryProvider.overrideWithValue(documents),
      pdfReaderRepositoryProvider.overrideWithValue(pdfs),
    ],
  );
}

void main() {
  test(
    'loads document metadata, PDF and citation state for the active user',
    () async {
      final pdfs = FakePdfReaderRepository(Success<File>(File('cached.pdf')));
      final container = _container(
        documents: FakeDocumentRepository(documents: [readerDocument()]),
        pdfs: pdfs,
      );
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .onAuthenticated(makeTestUser(id: 'reader-user'));
      const request = PdfReaderRequest(
        documentId: 'document-1',
        page: 2,
        excerpt: 'An important citation.',
      );
      final subscription = container.listen(
        pdfReaderViewModelProvider(request),
        (_, __) {},
      );
      addTearDown(subscription.close);
      await _allowLoadToFinish();

      final state = container.read(pdfReaderViewModelProvider(request));
      expect(state.document?.courseId, 'course-1');
      expect(state.file?.path, 'cached.pdf');
      expect(state.currentPage, 2);
      expect(state.totalPages, 4);
      expect(state.highlightExcerpt, 'An important citation.');
      expect(state.isPreviewMode, isTrue);
      expect(state.isLoading, isFalse);
      expect(pdfs.loadedUserId, 'reader-user');
      expect(pdfs.loadedDocumentId, 'document-1');
      expect(pdfs.loadedPage, 2);
      expect(pdfs.loadPageCalls, 1);
      expect(pdfs.loadCalls, 0);

      final viewModel = container.read(
        pdfReaderViewModelProvider(request).notifier,
      );
      viewModel.onDocumentReady(1);
      expect(container.read(pdfReaderViewModelProvider(request)).totalPages, 4);

      await viewModel.loadFullDocument(targetPage: 3);
      final fullState = container.read(pdfReaderViewModelProvider(request));
      expect(fullState.isPreviewMode, isFalse);
      expect(fullState.currentPage, 3);
      expect(pdfs.loadCalls, 1);
    },
  );

  test('clamps first, last and out-of-range pages to the PDF bounds', () async {
    final pdfs = FakePdfReaderRepository(Success<File>(File('cached.pdf')));
    final container = _container(
      documents: FakeDocumentRepository(
        documents: [readerDocument(pageCount: 5)],
      ),
      pdfs: pdfs,
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(makeTestUser(id: 'reader-user'));
    const request = PdfReaderRequest(documentId: 'document-1', page: 1);
    final subscription = container.listen(
      pdfReaderViewModelProvider(request),
      (_, __) {},
    );
    addTearDown(subscription.close);
    await _allowLoadToFinish();

    final viewModel = container.read(
      pdfReaderViewModelProvider(request).notifier,
    );
    expect(container.read(pdfReaderViewModelProvider(request)).currentPage, 1);
    viewModel.onDocumentReady(5);
    expect(viewModel.setCurrentPage(0), 1);
    expect(viewModel.setCurrentPage(5), 5);
    expect(viewModel.setCurrentPage(6), 5);
    expect(container.read(pdfReaderViewModelProvider(request)).totalPages, 5);
  });

  test(
    'clamps a citation page beyond the final page to the last page',
    () async {
      final pdfs = FakePdfReaderRepository(Success<File>(File('cached.pdf')));
      final container = _container(
        documents: FakeDocumentRepository(
          documents: [readerDocument(pageCount: 5)],
        ),
        pdfs: pdfs,
      );
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .onAuthenticated(makeTestUser(id: 'reader-user'));
      const request = PdfReaderRequest(documentId: 'document-1', page: 99);
      final subscription = container.listen(
        pdfReaderViewModelProvider(request),
        (_, __) {},
      );
      addTearDown(subscription.close);
      await _allowLoadToFinish();

      expect(
        container.read(pdfReaderViewModelProvider(request)).currentPage,
        5,
      );
    },
  );

  test(
    'shows a retryable network error and clears it after retry succeeds',
    () async {
      final pdfs = FakePdfReaderRepository(
        const Failure<File>(readerOfflineError),
      );
      final container = _container(
        documents: FakeDocumentRepository(documents: [readerDocument()]),
        pdfs: pdfs,
      );
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .onAuthenticated(makeTestUser(id: 'reader-user'));
      const request = PdfReaderRequest(documentId: 'document-1');
      final subscription = container.listen(
        pdfReaderViewModelProvider(request),
        (_, __) {},
      );
      addTearDown(subscription.close);
      await _allowLoadToFinish();

      expect(
        container.read(pdfReaderViewModelProvider(request)).error?.message,
        readerOfflineError.message,
      );

      pdfs.result = Success<File>(File('cached.pdf'));
      await container
          .read(pdfReaderViewModelProvider(request).notifier)
          .retry();

      final state = container.read(pdfReaderViewModelProvider(request));
      expect(state.error, isNull);
      expect(state.file?.path, 'cached.pdf');
      expect(pdfs.loadCalls, 2);
    },
  );
}
