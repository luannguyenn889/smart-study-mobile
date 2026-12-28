import 'package:flutter/foundation.dart';

import '../../courses/data/course_model.dart';
import '../../progress/data/progress_models.dart';

/// Trạng thái bất biến (immutable) của màn Trang chủ học tập.
@immutable
class DashboardUiState {
  const DashboardUiState({
    this.isLoading = false,
    this.hasLoaded = false,
    this.courses = const <CourseModel>[],
    this.documentCounts = const <String, int>{},
    this.progressSummary,
    this.dueFlashcardsCount = 0,
    this.errorMessage,
  });

  final bool isLoading;
  final bool hasLoaded;
  final List<CourseModel> courses;
  final Map<String, int> documentCounts;
  final ProgressSummaryModel? progressSummary;
  final int dueFlashcardsCount;
  final String? errorMessage;

  /// Quy tắc UX (`design-rule.md`): chỉ hiển thị tối đa 3 môn ở mục Tiếp tục học.
  List<CourseModel> get recentCourses =>
      courses.take(3).toList(growable: false);

  int get streakDays => progressSummary?.streakDays ?? 0;
  double get averageQuizScore => progressSummary?.averageQuizScore ?? 0.0;
  int get totalQuizzesTaken => progressSummary?.totalQuizzesTaken ?? 0;
  double? get totalStudyHours => progressSummary?.totalStudyHours;

  int documentCountFor(String courseId) => documentCounts[courseId] ?? 0;

  DashboardUiState copyWith({
    bool? isLoading,
    bool? hasLoaded,
    List<CourseModel>? courses,
    Map<String, int>? documentCounts,
    ProgressSummaryModel? progressSummary,
    bool clearProgressSummary = false,
    int? dueFlashcardsCount,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DashboardUiState(
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      courses: courses ?? this.courses,
      documentCounts: documentCounts ?? this.documentCounts,
      progressSummary: clearProgressSummary
          ? null
          : (progressSummary ?? this.progressSummary),
      dueFlashcardsCount: dueFlashcardsCount ?? this.dueFlashcardsCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
