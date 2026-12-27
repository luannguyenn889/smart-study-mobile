import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/database/app_database.dart';
import 'package:smart_study_flutter/core/storage/user_scoped_pdf_cache.dart';
import 'package:smart_study_flutter/features/courses/data/course_api.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_api.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';

import '../../helpers/fakes.dart';

void main() {
  late AppDatabase database;
  late Directory temporaryDirectory;
  late UserScopedPdfCache pdfCache;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'smart-study-pdf-delete-test-',
    );
    pdfCache = UserScopedPdfCache(
      temporaryDirectoryProvider: () async => temporaryDirectory,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  Dio dioForDelete() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'));
    dio.httpClientAdapter = FakeHttpClientAdapter((options) async {
      expect(options.method, 'DELETE');
      return ResponseBody.fromString('', 204);
    });
    return dio;
  }

  Future<File> writeCachedPdf(String documentId) async {
    final file = await pdfCache.fileFor(
      userId: 'user-a',
      documentId: documentId,
    );
    await file.parent.create(recursive: true);
    await file.writeAsString('%PDF-test');
    return file;
  }

  test('deleting a document clears its PDF cache and local metadata', () async {
    await database.saveDocument(
      CachedDocumentsCompanion.insert(
        id: 'document-1',
        userId: 'user-a',
        courseId: 'course-1',
        filename: 'reader.pdf',
        fileSizeBytes: 10,
        pageCount: 1,
        chunkCount: 1,
        status: 'READY',
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    final file = await writeCachedPdf('document-1');
    final dio = dioForDelete();
    final repository = DocumentRepositoryImpl(
      api: DocumentApi(dio),
      db: database,
      pdfCache: pdfCache,
    );

    final result = await repository.delete('user-a', 'document-1');

    expect(result, isA<Success<void>>());
    expect(await file.exists(), isFalse);
    expect(await database.documentsForUser('user-a'), isEmpty);
    dio.close();
  });

  test('deleting a course clears each cached PDF in that course', () async {
    await database.saveCourse(
      CachedCoursesCompanion.insert(
        id: 'course-1',
        userId: 'user-a',
        name: 'Reader course',
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    await database.saveDocuments([
      for (final id in ['document-1', 'document-2'])
        CachedDocumentsCompanion.insert(
          id: id,
          userId: 'user-a',
          courseId: 'course-1',
          filename: '$id.pdf',
          fileSizeBytes: 10,
          pageCount: 1,
          chunkCount: 1,
          status: 'READY',
          createdAt: 1,
          updatedAt: 1,
        ),
    ]);
    final files = await Future.wait([
      writeCachedPdf('document-1'),
      writeCachedPdf('document-2'),
    ]);
    final dio = dioForDelete();
    final repository = CourseRepositoryImpl(
      api: CourseApi(dio),
      db: database,
      pdfCache: pdfCache,
    );

    final result = await repository.delete('user-a', 'course-1');

    expect(result, isA<Success<void>>());
    for (final file in files) {
      expect(await file.exists(), isFalse);
    }
    expect(await database.coursesForUser('user-a'), isEmpty);
    expect(await database.documentsForUser('user-a'), isEmpty);
    dio.close();
  });
}
