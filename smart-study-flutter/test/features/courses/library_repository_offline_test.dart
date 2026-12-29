import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/database/app_database.dart';
import 'package:smart_study_flutter/core/storage/user_scoped_pdf_cache.dart';
import 'package:smart_study_flutter/features/courses/data/course_api.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_api.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';

class _OfflineCourseApi extends CourseApi {
  _OfflineCourseApi() : super(Dio());

  @override
  Future<List<CourseModel>> list() async => throw DioException(
    requestOptions: RequestOptions(path: '/courses'),
    type: DioExceptionType.connectionTimeout,
  );
}

class _OfflineDocumentApi extends DocumentApi {
  _OfflineDocumentApi() : super(Dio());

  @override
  Future<List<DocumentModel>> list({String? courseId}) async =>
      throw DioException(
        requestOptions: RequestOptions(path: '/documents'),
        type: DioExceptionType.receiveTimeout,
      );
}

void main() {
  late AppDatabase database;
  final pdfCache = UserScopedPdfCache(
    temporaryDirectoryProvider: () async => throw UnimplementedError(),
  );

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'course refresh timeout preserves scoped cache and returns network error',
    () async {
      final staleCourse = CachedCoursesCompanion.insert(
        id: 'course-a',
        userId: 'user-a',
        name: 'Cached course',
        createdAt: 1,
        updatedAt: 2,
      );
      await database.saveCourses([
        staleCourse,
        CachedCoursesCompanion.insert(
          id: 'course-b',
          userId: 'user-b',
          name: 'Other user course',
          createdAt: 1,
          updatedAt: 2,
        ),
      ]);

      final repository = CourseRepositoryImpl(
        api: _OfflineCourseApi(),
        db: database,
        pdfCache: pdfCache,
      );
      final result = await repository.refresh('user-a');

      expect(result.errorOrNull, isA<NetworkError>());
      expect(
        (await database.coursesForUser('user-a')).single.name,
        'Cached course',
      );
      expect(
        (await database.coursesForUser('user-b')).single.name,
        'Other user course',
      );
    },
  );

  test(
    'document refresh timeout preserves scoped cache and returns network error',
    () async {
      await database.saveDocuments([
        CachedDocumentsCompanion.insert(
          id: 'document-a',
          userId: 'user-a',
          courseId: 'course-a',
          filename: 'cached.pdf',
          fileSizeBytes: 12,
          pageCount: 1,
          chunkCount: 1,
          status: 'READY',
          createdAt: 1,
          updatedAt: 2,
        ),
        CachedDocumentsCompanion.insert(
          id: 'document-b',
          userId: 'user-b',
          courseId: 'course-b',
          filename: 'other.pdf',
          fileSizeBytes: 12,
          pageCount: 1,
          chunkCount: 1,
          status: 'READY',
          createdAt: 1,
          updatedAt: 2,
        ),
      ]);

      final repository = DocumentRepositoryImpl(
        api: _OfflineDocumentApi(),
        db: database,
        pdfCache: pdfCache,
      );
      final result = await repository.refresh('user-a');

      expect(result.errorOrNull, isA<NetworkError>());
      expect(
        (await database.documentsForUser('user-a')).single.filename,
        'cached.pdf',
      );
      expect(
        (await database.documentsForUser('user-b')).single.filename,
        'other.pdf',
      );
    },
  );
}
