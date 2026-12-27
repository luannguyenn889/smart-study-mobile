import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/storage/user_scoped_pdf_cache.dart';
import 'package:smart_study_flutter/features/documents/data/document_api.dart';
import 'package:smart_study_flutter/features/reader/data/pdf_reader_repository.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../helpers/fakes.dart';

Dio _dioReturning(int statusCode, List<int> bytes) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
  dio.httpClientAdapter = FakeHttpClientAdapter((_) async {
    return ResponseBody.fromBytes(
      bytes,
      statusCode,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/pdf'],
      },
    );
  });
  return dio;
}

UserScopedPdfCache _cache(Directory temporaryDirectory) => UserScopedPdfCache(
  temporaryDirectoryProvider: () async => temporaryDirectory,
);

Future<void> _validateFixture(File file) async {
  final content = await file.readAsString();
  if (content != '%PDF-valid') {
    throw const PdfException('Fixture PDF is corrupt.');
  }
}

void main() {
  late Directory temporaryDirectory;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'smart-study-pdf-reader-test-',
    );
  });

  tearDown(() async {
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'maps authentication and missing-file responses to typed errors',
    () async {
      for (final statusCode in <int>[401, 403, 404]) {
        final dio = _dioReturning(statusCode, utf8.encode('{}'));
        final repository = PdfReaderRepository(
          api: DocumentApi(dio),
          cache: _cache(temporaryDirectory),
        );

        final result = await repository.loadPdf(
          userId: 'user-a',
          documentId: 'document-1',
        );

        expect(result, isA<Failure<File>>());
        expect(result.errorOrNull?.statusCode, statusCode);
        if (statusCode == 404) {
          expect(result.errorOrNull, isA<NotFoundError>());
        } else {
          expect(result.errorOrNull, isA<UnauthorizedError>());
        }
        dio.close();
      }
    },
  );

  test('rejects a response that is not a PDF before caching it', () async {
    final dio = _dioReturning(200, <int>[1, 2, 3, 4, 5]);
    final repository = PdfReaderRepository(
      api: DocumentApi(dio),
      cache: _cache(temporaryDirectory),
    );

    final result = await repository.loadPdf(
      userId: 'user-a',
      documentId: 'document-1',
    );
    final cachedFile = await _cache(temporaryDirectory)
        .fileFor(userId: 'user-a', documentId: 'document-1');

    expect(result.errorOrNull, isA<InvalidPdfError>());
    expect(await cachedFile.exists(), isFalse);
    dio.close();
  });

  test('returns a valid cached PDF without making a network request', () async {
    var requests = 0;
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = FakeHttpClientAdapter((_) async {
      requests++;
      return ResponseBody.fromBytes(<int>[], 200);
    });
    final cache = _cache(temporaryDirectory);
    final cachedFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-1',
    );
    await cachedFile.parent.create(recursive: true);
    await cachedFile.writeAsString('%PDF-valid');
    final repository = PdfReaderRepository(
      api: DocumentApi(dio),
      cache: cache,
      validator: _validateFixture,
    );

    final result = await repository.loadPdf(
      userId: 'user-a',
      documentId: 'document-1',
    );

    expect(result.dataOrNull?.path, cachedFile.path);
    expect(requests, 0);
    dio.close();
  });

  test(
    'discards a corrupt cache and replaces it with a valid download',
    () async {
      final dio = _dioReturning(200, utf8.encode('%PDF-valid'));
      final cache = _cache(temporaryDirectory);
      final cachedFile = await cache.fileFor(
        userId: 'user-a',
        documentId: 'document-1',
      );
      await cachedFile.parent.create(recursive: true);
      await cachedFile.writeAsString('%PDF-corrupt');
      final repository = PdfReaderRepository(
        api: DocumentApi(dio),
        cache: cache,
        validator: _validateFixture,
      );

      final result = await repository.loadPdf(
        userId: 'user-a',
        documentId: 'document-1',
      );

      expect(result.dataOrNull?.path, cachedFile.path);
      expect(await cachedFile.readAsString(), '%PDF-valid');
      dio.close();
    },
  );

  test('reports offline errors without writing a cache file', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = FakeHttpClientAdapter((options) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });
    final cache = _cache(temporaryDirectory);
    final repository = PdfReaderRepository(
      api: DocumentApi(dio),
      cache: cache,
      validator: _validateFixture,
    );

    final result = await repository.loadPdf(
      userId: 'user-a',
      documentId: 'document-1',
    );
    final cachedFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-1',
    );

    expect(result.errorOrNull, isA<NetworkError>());
    expect(await cachedFile.exists(), isFalse);
    dio.close();
  });

  test('does not cache a download after the session changes', () async {
    var sessionIsCurrent = true;
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = FakeHttpClientAdapter((_) async {
      sessionIsCurrent = false;
      return ResponseBody.fromBytes(utf8.encode('%PDF-valid'), 200);
    });
    final cache = _cache(temporaryDirectory);
    final repository = PdfReaderRepository(
      api: DocumentApi(dio),
      cache: cache,
      validator: _validateFixture,
    );

    final result = await repository.loadPdf(
      userId: 'user-a',
      documentId: 'document-1',
      isSessionCurrent: () => sessionIsCurrent,
    );
    final cachedFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-1',
    );

    expect(result.errorOrNull, isA<SessionChangedError>());
    expect(await cachedFile.exists(), isFalse);
    dio.close();
  });

  test('loadPdfPage caches single page and prefers full cache when present', () async {
    var requestedPath = '';
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = FakeHttpClientAdapter((options) async {
      requestedPath = options.path;
      return ResponseBody.fromBytes(utf8.encode('%PDF-valid'), 200);
    });
    final cache = _cache(temporaryDirectory);
    final repository = PdfReaderRepository(
      api: DocumentApi(dio),
      cache: cache,
      validator: _validateFixture,
    );

    final preview = await repository.loadPdfPage(
      userId: 'user-a',
      documentId: 'document-1',
      page: 4,
    );
    expect(requestedPath, '/documents/document-1/pages/4/pdf');
    expect(preview.dataOrNull?.isSinglePagePreview, isTrue);
    expect(await preview.dataOrNull!.file.exists(), isTrue);

    final fullFile = await cache.fileFor(
      userId: 'user-a',
      documentId: 'document-1',
    );
    await fullFile.parent.create(recursive: true);
    await fullFile.writeAsString('%PDF-valid');

    final fromFull = await repository.loadPdfPage(
      userId: 'user-a',
      documentId: 'document-1',
      page: 4,
    );
    expect(fromFull.dataOrNull?.isSinglePagePreview, isFalse);
    expect(fromFull.dataOrNull?.file.path, fullFile.path);

    await cache.clearDocumentCache(userId: 'user-a', documentId: 'document-1');
    expect(await preview.dataOrNull!.file.exists(), isFalse);
    expect(await fullFile.exists(), isFalse);
    dio.close();
  });
}
