import 'dart:io';

import 'package:drift/drift.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/storage/user_scoped_pdf_cache.dart';
import 'document_api.dart';
import 'document_model.dart';

abstract interface class DocumentRepository {
  Future<List<DocumentModel>> readCached(String userId, {String? courseId});
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  });
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  });
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  );
  Future<Result<void>> delete(String userId, String documentId);
  Future<Result<List<int>>> readPdf(String documentId);
}

class DocumentRepositoryImpl implements DocumentRepository {
  const DocumentRepositoryImpl({
    required this._api,
    required this._db,
    required this._pdfCache,
  });

  final DocumentApi _api;
  final AppDatabase _db;
  final UserScopedPdfCache _pdfCache;

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async {
    final rows = await _db.documentsForUser(userId, courseId: courseId);
    return rows
        .map(
          (row) => DocumentModel(
            id: row.id,
            userId: row.userId,
            courseId: row.courseId,
            filename: row.filename,
            fileSizeBytes: row.fileSizeBytes,
            pageCount: row.pageCount,
            chunkCount: row.chunkCount,
            status: DocumentStatus.fromApiValue(row.status),
            errorMessage: row.errorMessage,
            createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async {
    try {
      final documents = await _api.list(courseId: courseId);
      final owned = documents
          .where(
            (document) =>
                document.userId == userId &&
                (courseId == null || document.courseId == courseId),
          )
          .toList(growable: false);
      await _db.replaceDocumentsForUser(
        userId,
        owned.map(_toCompanion).toList(growable: false),
        courseId: courseId,
      );
      return Success<List<DocumentModel>>(owned);
    } on DioException catch (error) {
      return Failure<List<DocumentModel>>(AppError.fromDioException(error));
    }
  }

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) async {
    try {
      final document = await _api.upload(
        courseId: courseId,
        filename: filename,
        bytes: bytes,
      );
      if (document.userId != userId) {
        return const Failure<DocumentModel>(
          UnknownError(
            message: 'Máy chủ trả về tài liệu không thuộc tài khoản hiện tại.',
          ),
        );
      }
      await _db.saveDocument(_toCompanion(document));
      return Success<DocumentModel>(document);
    } on DioException catch (error) {
      return Failure<DocumentModel>(AppError.fromDioException(error));
    }
  }

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) async {
    try {
      final json = await _api.getStatus(document.id);
      final updated = DocumentModel.fromStatusJson(
        json,
        userId: userId,
        courseId: document.courseId,
        fileSizeBytes: document.fileSizeBytes,
        createdAt: document.createdAt,
      );
      await _db.saveDocument(_toCompanion(updated));
      return Success<DocumentModel>(updated);
    } on DioException catch (error) {
      return Failure<DocumentModel>(AppError.fromDioException(error));
    }
  }

  @override
  Future<Result<void>> delete(String userId, String documentId) async {
    try {
      await _api.delete(documentId);
      await _db.deleteDocument(userId, documentId);
      await _pdfCache.clearDocumentCache(
        userId: userId,
        documentId: documentId,
      );
      return const Success<void>(null);
    } on DioException catch (error) {
      return Failure<void>(AppError.fromDioException(error));
    } on FileSystemException {
      return const Failure<void>(
        UnknownError(message: 'Đã xóa tài liệu nhưng không dọn được PDF tạm.'),
      );
    }
  }

  @override
  Future<Result<List<int>>> readPdf(String documentId) async {
    try {
      return Success<List<int>>(await _api.readPdf(documentId));
    } on DioException catch (error) {
      return Failure<List<int>>(AppError.fromDioException(error));
    }
  }

  CachedDocumentsCompanion _toCompanion(DocumentModel document) =>
      CachedDocumentsCompanion.insert(
        id: document.id,
        userId: document.userId,
        courseId: document.courseId,
        filename: document.filename,
        fileSizeBytes: document.fileSizeBytes,
        pageCount: document.pageCount,
        chunkCount: document.chunkCount,
        status: document.status.apiValue,
        errorMessage: Value(document.errorMessage),
        createdAt: document.createdAt.millisecondsSinceEpoch,
        updatedAt: document.updatedAt.millisecondsSinceEpoch,
      );
}

final documentApiProvider = Provider<DocumentApi>(
  (ref) => DocumentApi(ref.watch(dioProvider)),
);

final documentRepositoryProvider = Provider<DocumentRepository>(
  (ref) => DocumentRepositoryImpl(
    api: ref.watch(documentApiProvider),
    db: ref.watch(appDatabaseProvider),
    pdfCache: ref.watch(userScopedPdfCacheProvider),
  ),
);
