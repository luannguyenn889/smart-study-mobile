import 'dart:io';

import 'package:drift/drift.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/storage/user_scoped_pdf_cache.dart';
import 'course_api.dart';
import 'course_model.dart';

abstract interface class CourseRepository {
  Future<List<CourseModel>> readCached(String userId);
  Future<Result<List<CourseModel>>> refresh(String userId);
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  });
  Future<Result<void>> delete(String userId, String courseId);
}

class CourseRepositoryImpl implements CourseRepository {
  const CourseRepositoryImpl({
    required this._api,
    required this._db,
    required this._pdfCache,
  });

  final CourseApi _api;
  final AppDatabase _db;
  final UserScopedPdfCache _pdfCache;

  @override
  Future<List<CourseModel>> readCached(String userId) async {
    final rows = await _db.coursesForUser(userId);
    return rows
        .map(
          (row) => CourseModel(
            id: row.id,
            userId: row.userId,
            name: row.name,
            description: row.description,
            colorHex: row.colorHex,
            createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async {
    try {
      final courses = await _api.list();
      final ownedCourses = courses
          .where((course) => course.userId == userId)
          .toList(growable: false);
      await _db.replaceCoursesForUser(
        userId,
        ownedCourses
            .map(
              (course) => CachedCoursesCompanion.insert(
                id: course.id,
                userId: course.userId,
                name: course.name,
                description: Value(course.description),
                colorHex: Value(course.colorHex),
                createdAt: course.createdAt.millisecondsSinceEpoch,
                updatedAt: course.updatedAt.millisecondsSinceEpoch,
              ),
            )
            .toList(growable: false),
      );
      return Success<List<CourseModel>>(ownedCourses);
    } on DioException catch (error) {
      return Failure<List<CourseModel>>(AppError.fromDioException(error));
    }
  }

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) async {
    try {
      final course = courseId == null
          ? await _api.create(
              name: name,
              description: description,
              colorHex: colorHex,
            )
          : await _api.update(
              courseId,
              name: name,
              description: description,
              colorHex: colorHex,
            );
      if (course.userId != userId) {
        return const Failure<CourseModel>(
          UnknownError(
            message: 'Máy chủ trả về môn học không thuộc tài khoản hiện tại.',
          ),
        );
      }
      await _db.saveCourse(
        CachedCoursesCompanion.insert(
          id: course.id,
          userId: course.userId,
          name: course.name,
          description: Value(course.description),
          colorHex: Value(course.colorHex),
          createdAt: course.createdAt.millisecondsSinceEpoch,
          updatedAt: course.updatedAt.millisecondsSinceEpoch,
        ),
      );
      return Success<CourseModel>(course);
    } on DioException catch (error) {
      return Failure<CourseModel>(AppError.fromDioException(error));
    }
  }

  @override
  Future<Result<void>> delete(String userId, String courseId) async {
    try {
      final documents = await _db.documentsForUser(userId, courseId: courseId);
      await _api.delete(courseId);
      await Future.wait<void>(
        documents.map(
          (document) => _pdfCache.clearDocumentCache(
            userId: userId,
            documentId: document.id,
          ),
        ),
      );
      await _db.deleteCourse(userId, courseId);
      return const Success<void>(null);
    } on DioException catch (error) {
      return Failure<void>(AppError.fromDioException(error));
    } on FileSystemException {
      return const Failure<void>(
        UnknownError(message: 'Đã xóa môn học nhưng không dọn được PDF tạm.'),
      );
    }
  }
}

final courseApiProvider = Provider<CourseApi>(
  (ref) => CourseApi(ref.watch(dioProvider)),
);

final courseRepositoryProvider = Provider<CourseRepository>(
  (ref) => CourseRepositoryImpl(
    api: ref.watch(courseApiProvider),
    db: ref.watch(appDatabaseProvider),
    pdfCache: ref.watch(userScopedPdfCacheProvider),
  ),
);
