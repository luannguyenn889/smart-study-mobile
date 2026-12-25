import 'package:flutter/foundation.dart';

import '../../courses/data/course_model.dart';

/// Trạng thái bất biến (immutable) của màn Trang chủ học tập.
@immutable
class DashboardUiState {
  const DashboardUiState({
    this.isLoading = false,
    this.hasLoaded = false,
    this.courses = const <CourseModel>[],
    this.documentCounts = const <String, int>{},
    this.errorMessage,
  });

  final bool isLoading;
  final bool hasLoaded;
  final List<CourseModel> courses;
  final Map<String, int> documentCounts;
  final String? errorMessage;

  /// Quy tắc UX (`design-rule.md`): chỉ hiển thị tối đa 3 môn ở mục Tiếp tục học.
  List<CourseModel> get recentCourses =>
      courses.take(3).toList(growable: false);

  int documentCountFor(String courseId) => documentCounts[courseId] ?? 0;

  DashboardUiState copyWith({
    bool? isLoading,
    bool? hasLoaded,
    List<CourseModel>? courses,
    Map<String, int>? documentCounts,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DashboardUiState(
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      courses: courses ?? this.courses,
      documentCounts: documentCounts ?? this.documentCounts,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
