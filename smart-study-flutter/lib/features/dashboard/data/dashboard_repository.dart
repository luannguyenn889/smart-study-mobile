import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import '../../courses/data/course_model.dart';
import '../../courses/data/course_repository.dart';
import '../../documents/data/document_model.dart';
import '../../documents/data/document_repository.dart';
import '../../progress/data/progress_models.dart';
import '../../progress/data/progress_repository.dart';

/// Dữ liệu hiển thị trên Trang chủ (Sprint 3):
/// danh sách môn thật, số tài liệu, thống kê 7 ngày (`GET /progress/summary`)
/// và số thẻ Flashcard đến hạn (`GET /flashcards/review`).
@immutable
class DashboardData {
  const DashboardData({
    this.courses = const <CourseModel>[],
    this.documentCounts = const <String, int>{},
    this.progressSummary,
    this.dueFlashcardsCount = 0,
  });

  final List<CourseModel> courses;
  final Map<String, int> documentCounts;
  final ProgressSummaryModel? progressSummary;
  final int dueFlashcardsCount;
}

/// Hợp đồng truy xuất dữ liệu cho màn Trang chủ (TV2).
abstract interface class DashboardRepository {
  Future<DashboardData> readCached(String userId);
  Future<Result<DashboardData>> refresh(String userId);
}

/// Triển khai kết hợp `CourseRepository`, `DocumentRepository`, `ProgressRepository`
/// và endpoint `GET /api/v1/flashcards/review`.
class DashboardRepositoryImpl implements DashboardRepository {
  const DashboardRepositoryImpl({
    required this.courseRepository,
    required this.documentRepository,
    required this.progressRepository,
    required this.dio,
  });

  final CourseRepository courseRepository;
  final DocumentRepository documentRepository;
  final ProgressRepository progressRepository;
  final Dio dio;

  @override
  Future<DashboardData> readCached(String userId) async {
    List<CourseModel> courses = const <CourseModel>[];
    List<DocumentModel> documents = const <DocumentModel>[];
    ProgressSummaryModel? progress;

    try {
      courses = await courseRepository.readCached(userId);
      documents = await documentRepository.readCached(userId);
    } catch (_) {}

    try {
      progress = await progressRepository.readCached(userId);
    } catch (_) {}

    return DashboardData(
      courses: _sortNewestFirst(courses),
      documentCounts: _countByCourse(documents),
      progressSummary: progress,
      dueFlashcardsCount: progress?.dueFlashcardsCount ?? 0,
    );
  }

  @override
  Future<Result<DashboardData>> refresh(String userId) async {
    final courseResult = await courseRepository.refresh(userId);
    if (courseResult is Failure<List<CourseModel>>) {
      return Failure<DashboardData>(courseResult.error);
    }

    final courses = _sortNewestFirst(courseResult.dataOrNull ?? const []);

    // Gọi song song tài liệu, tiến độ tổng quan và số thẻ Flashcard đến hạn.
    final documentFuture = documentRepository.refresh(userId);
    final progressFuture = progressRepository.refresh(userId);
    final dueCardsFuture = _fetchDueFlashcardsCount();

    final documentResult = await documentFuture;
    final progressResult = await progressFuture;
    final dueCardsFromApi = await dueCardsFuture;

    final documents =
        documentResult.dataOrNull ?? await _safeReadCachedDocuments(userId);
    final progress =
        progressResult.dataOrNull ?? await _safeReadCachedProgress(userId);
    final dueCount = dueCardsFromApi ?? progress?.dueFlashcardsCount ?? 0;

    return Success<DashboardData>(
      DashboardData(
        courses: courses,
        documentCounts: _countByCourse(documents),
        progressSummary: progress,
        dueFlashcardsCount: dueCount,
      ),
    );
  }

  Future<int?> _fetchDueFlashcardsCount() async {
    try {
      final response = await dio.get<List<dynamic>>('/flashcards/review');
      return response.data?.length;
    } catch (_) {
      return null;
    }
  }

  Future<List<DocumentModel>> _safeReadCachedDocuments(String userId) async {
    try {
      return await documentRepository.readCached(userId);
    } catch (_) {
      return const <DocumentModel>[];
    }
  }

  Future<ProgressSummaryModel?> _safeReadCachedProgress(String userId) async {
    try {
      return await progressRepository.readCached(userId);
    } catch (_) {
      return null;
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
    progressRepository: ref.watch(progressRepositoryProvider),
    dio: ref.watch(dioProvider),
  ),
);
