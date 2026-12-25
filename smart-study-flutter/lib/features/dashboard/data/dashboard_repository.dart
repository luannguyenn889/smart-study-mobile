import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/result.dart';
import '../../courses/data/course_model.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';

/// Dữ liệu hiển thị trên Trang chủ ở Sprint 2:
/// danh sách môn học thật từ `GET /courses` và số lượng tài liệu mỗi môn.
/// (Thống kê 7 ngày và Flashcards đến hạn sẽ bổ sung ở Sprint 3).
@immutable
class DashboardData {
  const DashboardData({
    this.courses = const <CourseModel>[],
    this.documentCounts = const <String, int>{},
  });

  final List<CourseModel> courses;
  final Map<String, int> documentCounts;
}

/// Hợp đồng truy xuất dữ liệu cho màn Trang chủ (TV2).
abstract interface class DashboardRepository {
  Future<DashboardData> readCached(String userId);
  Future<Result<DashboardData>> refresh(String userId);
}

/// Triển khai dùng lại `CourseRepository` và `DocumentRepository` của TV3
/// (theo quy ước dùng chung repository giữa các feature).
class DashboardRepositoryImpl implements DashboardRepository {
  const DashboardRepositoryImpl({
    required CourseRepository courseRepository,
    required DocumentRepository documentRepository,
  }) : _courseRepository = courseRepository,
       _documentRepository = documentRepository;

  final CourseRepository _courseRepository;
  final DocumentRepository _documentRepository;

  @override
  Future<DashboardData> readCached(String userId) async {
    try {
      final courses = await _courseRepository.readCached(userId);
      final documents = await _documentRepository.readCached(userId);
      return DashboardData(
        courses: _sortNewestFirst(courses),
        documentCounts: _countByCourse(documents),
      );
    } catch (_) {
      return const DashboardData();
    }
  }

  @override
  Future<Result<DashboardData>> refresh(String userId) async {
    final courseResult = await _courseRepository.refresh(userId);
    if (courseResult is Failure<List<CourseModel>>) {
      return Failure<DashboardData>(courseResult.error);
    }

    final courses = _sortNewestFirst(courseResult.dataOrNull ?? const []);

    // Tải thêm danh sách tài liệu để đếm số tệp của từng môn (nếu lỗi vẫn giữ danh sách môn).
    final documentResult = await _documentRepository.refresh(userId);
    final documents =
        documentResult.dataOrNull ??
        await _safeReadCachedDocuments(userId);

    return Success<DashboardData>(
      DashboardData(
        courses: courses,
        documentCounts: _countByCourse(documents),
      ),
    );
  }

  Future<List<DocumentModel>> _safeReadCachedDocuments(String userId) async {
    try {
      return await _documentRepository.readCached(userId);
    } catch (_) {
      return const <DocumentModel>[];
    }
  }

  List<CourseModel> _sortNewestFirst(List<CourseModel> courses) {
    final sorted = List<CourseModel>.of(courses)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List<CourseModel>.unmodifiable(sorted);
  }

  Map<String, int> _countByCourse(List<DocumentModel> documents) {
    final counts = <String, int>{};
    for (final doc in documents) {
      counts[doc.courseId] = (counts[doc.courseId] ?? 0) + 1;
    }
    return Map<String, int>.unmodifiable(counts);
  }
}

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepositoryImpl(
    courseRepository: ref.watch(courseRepositoryProvider),
    documentRepository: ref.watch(documentRepositoryProvider),
  ),
);
