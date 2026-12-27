import 'dart:io';

import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/reader/data/pdf_reader_repository.dart';

class FakeCourseRepository implements CourseRepository {
  FakeCourseRepository({this.courses = const <CourseModel>[]});

  final List<CourseModel> courses;

  @override
  Future<List<CourseModel>> readCached(String userId) async => courses
      .where((course) => course.userId == userId)
      .toList(growable: false);

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      Success<List<CourseModel>>(
        courses
            .where((course) => course.userId == userId)
            .toList(growable: false),
      );

  @override
  Future<Result<void>> delete(String userId, String courseId) =>
      throw UnimplementedError();

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) => throw UnimplementedError();
}

class FakeDocumentRepository implements DocumentRepository {
  FakeDocumentRepository({
    this.documents = const <DocumentModel>[],
    this.refreshResult,
  });

  final List<DocumentModel> documents;
  final Result<List<DocumentModel>>? refreshResult;

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async {
    return documents
        .where(
          (document) =>
              document.userId == userId &&
              (courseId == null || document.courseId == courseId),
        )
        .toList(growable: false);
  }

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async =>
      refreshResult ??
      Success<List<DocumentModel>>(
        documents
            .where(
              (document) =>
                  document.userId == userId &&
                  (courseId == null || document.courseId == courseId),
            )
            .toList(growable: false),
      );

  @override
  Future<Result<void>> delete(String userId, String documentId) =>
      throw UnimplementedError();

  @override
  Future<Result<List<int>>> readPdf(String documentId) =>
      throw UnimplementedError();

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) => throw UnimplementedError();

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) => throw UnimplementedError();
}

class FakePdfReaderRepository implements PdfReaderRepository {
  FakePdfReaderRepository(this.result, {this.pagePreviewResult});

  Result<File> result;
  Result<PdfLoadedFile>? pagePreviewResult;
  int loadCalls = 0;
  int loadPageCalls = 0;
  String? loadedUserId;
  String? loadedDocumentId;
  int? loadedPage;
  bool Function()? sessionValidator;

  @override
  Future<Result<File>> loadPdf({
    required String userId,
    required String documentId,
    bool Function()? isSessionCurrent,
  }) async {
    loadCalls++;
    loadedUserId = userId;
    loadedDocumentId = documentId;
    sessionValidator = isSessionCurrent;
    return result;
  }

  @override
  Future<Result<PdfLoadedFile>> loadPdfPage({
    required String userId,
    required String documentId,
    required int page,
    bool Function()? isSessionCurrent,
  }) async {
    loadPageCalls++;
    loadedUserId = userId;
    loadedDocumentId = documentId;
    loadedPage = page;
    sessionValidator = isSessionCurrent;
    final override = pagePreviewResult;
    if (override != null) return override;
    return switch (result) {
      Success<File>(:final data) => Success<PdfLoadedFile>(
        PdfLoadedFile(file: data, isSinglePagePreview: true),
      ),
      Failure<File>(:final error) => Failure<PdfLoadedFile>(error),
    };
  }

  String? chunkContent;

  @override
  Future<String?> loadChunkContent({
    required String documentId,
    required String chunkId,
  }) async => chunkContent;
}

DocumentModel readerDocument({
  String id = 'document-1',
  String userId = 'reader-user',
  String courseId = 'course-1',
  int pageCount = 4,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return DocumentModel(
    id: id,
    userId: userId,
    courseId: courseId,
    filename: 'Reader source.pdf',
    fileSizeBytes: 1024,
    pageCount: pageCount,
    chunkCount: 3,
    status: DocumentStatus.ready,
    createdAt: now,
    updatedAt: now,
  );
}

CourseModel readerCourse({
  String id = 'course-1',
  String userId = 'reader-user',
}) {
  final now = DateTime.utc(2026, 1, 1);
  return CourseModel(
    id: id,
    userId: userId,
    name: 'Reader course',
    description: null,
    colorHex: null,
    createdAt: now,
    updatedAt: now,
  );
}

const AppError readerOfflineError = NetworkError(
  message: 'Không có kết nối mạng.',
);
