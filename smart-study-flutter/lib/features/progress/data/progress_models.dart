import 'package:flutter/foundation.dart';

/// Tiến độ chi tiết theo từng môn học từ `GET /api/v1/progress/summary`.
@immutable
class CourseProgressItem {
  const CourseProgressItem({
    required this.courseId,
    required this.courseName,
    required this.documentsReady,
    required this.quizzesTaken,
    required this.averageScore,
  });

  final String courseId;
  final String courseName;
  final int documentsReady;
  final int quizzesTaken;
  final double averageScore;

  factory CourseProgressItem.fromJson(Map<String, dynamic> json) {
    return CourseProgressItem(
      courseId: json['course_id'] as String? ?? '',
      courseName: json['course_name'] as String? ?? '',
      documentsReady: (json['documents_ready'] as num?)?.toInt() ?? 0,
      quizzesTaken: (json['quizzes_taken'] as num?)?.toInt() ?? 0,
      averageScore: (json['average_score'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'course_id': courseId,
    'course_name': courseName,
    'documents_ready': documentsReady,
    'quizzes_taken': quizzesTaken,
    'average_score': averageScore,
  };
}

/// Chủ đề yếu tổng hợp từ các câu trả lời Quiz sai (tối đa 5 chủ đề).
@immutable
class WeakTopicItem {
  const WeakTopicItem({
    required this.topic,
    required this.wrongCount,
    this.courseId,
    this.courseName,
  });

  final String topic;
  final int wrongCount;
  final String? courseId;
  final String? courseName;

  factory WeakTopicItem.fromJson(Map<String, dynamic> json) {
    return WeakTopicItem(
      topic: json['topic'] as String? ?? '',
      wrongCount: (json['wrong_count'] as num?)?.toInt() ?? 0,
      courseId: json['course_id'] as String?,
      courseName: json['course_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'topic': topic,
    'wrong_count': wrongCount,
    'course_id': courseId,
    'course_name': courseName,
  };
}

/// Hoạt động học tập của 1 ngày trong 7 ngày lịch gần nhất.
@immutable
class DailyActivityItem {
  const DailyActivityItem({
    required this.date,
    required this.dayLabel,
    this.studyMinutes,
    this.activitiesCount = 0,
  });

  final String date;
  final String dayLabel;

  /// `null` khi chưa có phiên học ghi nhận thời lượng (không suy diễn từ số lượt).
  final int? studyMinutes;
  final int activitiesCount;

  factory DailyActivityItem.fromJson(Map<String, dynamic> json) {
    return DailyActivityItem(
      date: json['date'] as String? ?? '',
      dayLabel: json['day_label'] as String? ?? '',
      studyMinutes: (json['study_minutes'] as num?)?.toInt(),
      activitiesCount: (json['activities_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'date': date,
    'day_label': dayLabel,
    'study_minutes': studyMinutes,
    'activities_count': activitiesCount,
  };
}

/// Tổng hợp tiến độ học tập toàn tài khoản từ `GET /api/v1/progress/summary`.
@immutable
class ProgressSummaryModel {
  const ProgressSummaryModel({
    this.totalCourses = 0,
    this.totalDocumentsReady = 0,
    this.totalQuizzesTaken = 0,
    this.averageQuizScore = 0.0,
    this.dueFlashcardsCount = 0,
    this.streakDays = 0,
    this.totalStudyMinutes,
    this.totalStudyHours,
    this.timezone = 'UTC',
    this.weeklyActivity = const <DailyActivityItem>[],
    this.courses = const <CourseProgressItem>[],
    this.weakTopics = const <WeakTopicItem>[],
  });

  final int totalCourses;
  final int totalDocumentsReady;
  final int totalQuizzesTaken;
  final double averageQuizScore;
  final int dueFlashcardsCount;
  final int streakDays;
  final int? totalStudyMinutes;
  final double? totalStudyHours;
  final String timezone;
  final List<DailyActivityItem> weeklyActivity;
  final List<CourseProgressItem> courses;
  final List<WeakTopicItem> weakTopics;

  /// Có dữ liệu thời lượng học hợp lệ trong 7 ngày gần nhất hay không.
  bool get hasWeeklyStudyDuration =>
      weeklyActivity.any((day) => day.studyMinutes != null);

  /// Tổng số phút học trong 7 ngày gần nhất (null nếu chưa có dữ liệu thời lượng).
  int? get weeklyStudyMinutes {
    if (!hasWeeklyStudyDuration) return null;
    return weeklyActivity.fold<int>(
      0,
      (sum, day) => sum + (day.studyMinutes ?? 0),
    );
  }

  /// Tổng số lượt hoạt động (quiz + flashcard + phiên học) trong 7 ngày gần nhất.
  int get weeklyActivitiesCount =>
      weeklyActivity.fold<int>(0, (sum, day) => sum + day.activitiesCount);

  /// Chưa có bất kỳ dữ liệu học tập nào để hiển thị trạng thái Empty.
  bool get isCompletelyEmpty =>
      totalCourses == 0 &&
      totalQuizzesTaken == 0 &&
      dueFlashcardsCount == 0 &&
      streakDays == 0 &&
      weeklyActivitiesCount == 0;

  factory ProgressSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawCourses = json['courses'] as List<dynamic>? ?? const <dynamic>[];
    final rawWeak = json['weak_topics'] as List<dynamic>? ?? const <dynamic>[];
    final rawWeekly =
        json['weekly_activity'] as List<dynamic>? ?? const <dynamic>[];

    return ProgressSummaryModel(
      totalCourses: (json['total_courses'] as num?)?.toInt() ?? 0,
      totalDocumentsReady:
          (json['total_documents_ready'] as num?)?.toInt() ?? 0,
      totalQuizzesTaken: (json['total_quizzes_taken'] as num?)?.toInt() ?? 0,
      averageQuizScore: (json['average_quiz_score'] as num?)?.toDouble() ?? 0.0,
      dueFlashcardsCount:
          (json['due_flashcards_count'] as num?)?.toInt() ?? 0,
      streakDays: (json['streak_days'] as num?)?.toInt() ?? 0,
      totalStudyMinutes: (json['total_study_minutes'] as num?)?.toInt(),
      totalStudyHours: (json['total_study_hours'] as num?)?.toDouble(),
      timezone: json['timezone'] as String? ?? 'UTC',
      weeklyActivity: rawWeekly
          .whereType<Map<String, dynamic>>()
          .map(DailyActivityItem.fromJson)
          .toList(growable: false),
      courses: rawCourses
          .whereType<Map<String, dynamic>>()
          .map(CourseProgressItem.fromJson)
          .toList(growable: false),
      weakTopics: rawWeak
          .whereType<Map<String, dynamic>>()
          .map(WeakTopicItem.fromJson)
          .take(5)
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'total_courses': totalCourses,
    'total_documents_ready': totalDocumentsReady,
    'total_quizzes_taken': totalQuizzesTaken,
    'average_quiz_score': averageQuizScore,
    'due_flashcards_count': dueFlashcardsCount,
    'streak_days': streakDays,
    'total_study_minutes': totalStudyMinutes,
    'total_study_hours': totalStudyHours,
    'timezone': timezone,
    'weekly_activity': weeklyActivity.map((e) => e.toJson()).toList(),
    'courses': courses.map((e) => e.toJson()).toList(),
    'weak_topics': weakTopics.map((e) => e.toJson()).toList(),
  };
}
