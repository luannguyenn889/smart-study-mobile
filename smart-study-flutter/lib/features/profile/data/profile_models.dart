import 'package:flutter/material.dart';

@immutable
class ProfileStats {
  const ProfileStats({
    this.totalCourses = 0,
    this.totalDocumentsReady = 0,
    this.totalQuizzesTaken = 0,
    this.averageQuizScore = 0,
    this.dueFlashcardsCount = 0,
    this.totalStudyMinutes,
    this.streakDays,
  });

  final int totalCourses;
  final int totalDocumentsReady;
  final int totalQuizzesTaken;
  final double averageQuizScore;
  final int dueFlashcardsCount;

  /// Verified study duration in minutes from timed study sessions.
  /// Null or <= 0 means no reliable duration data is available yet.
  final int? totalStudyMinutes;

  /// Consecutive active study days; null when backend does not provide it yet.
  final int? streakDays;

  String get formattedStudyHours => formattedStudyHoursFor(isEnglish: false);

  String formattedStudyHoursFor({required bool isEnglish}) {
    final minutes = totalStudyMinutes;
    if (minutes == null || minutes <= 0) {
      return isEnglish ? 'No data yet' : 'Chưa có dữ liệu';
    }
    if (minutes < 60) {
      return isEnglish ? '$minutes min' : '$minutes phút';
    }
    final hours = minutes / 60.0;
    final formatted = hours == hours.roundToDouble()
        ? hours.round().toString()
        : hours.toStringAsFixed(1);
    return isEnglish ? '$formatted hrs' : '$formatted giờ';
  }

  String get formattedDocuments => '$totalDocumentsReady PDF';

  String get formattedStreak => formattedStreakFor(isEnglish: false);

  String formattedStreakFor({required bool isEnglish}) {
    final days = streakDays;
    if (days == null) {
      return isEnglish ? 'No data yet' : 'Chưa có dữ liệu';
    }
    return isEnglish ? '$days days' : '$days ngày';
  }

  factory ProfileStats.fromProgressJson(Map<String, dynamic> json) {
    int? parsedMinutes = (json['total_study_minutes'] as num?)?.toInt();
    if (parsedMinutes == null) {
      final weekly = json['weekly_activity'] ?? json['last_7_days'];
      if (weekly is List) {
        var sum = 0;
        var hasNumericMinutes = false;
        for (final entry in weekly) {
          if (entry is Map<String, dynamic>) {
            final m = (entry['study_minutes'] ?? entry['minutes']) as num?;
            if (m != null) {
              hasNumericMinutes = true;
              sum += m.toInt();
            }
          }
        }
        if (hasNumericMinutes) {
          parsedMinutes = sum;
        }
      }
    }

    return ProfileStats(
      totalCourses: (json['total_courses'] as num?)?.toInt() ?? 0,
      totalDocumentsReady: (json['total_documents_ready'] as num?)?.toInt() ?? 0,
      totalQuizzesTaken: (json['total_quizzes_taken'] as num?)?.toInt() ?? 0,
      averageQuizScore: (json['average_quiz_score'] as num?)?.toDouble() ?? 0,
      dueFlashcardsCount: (json['due_flashcards_count'] as num?)?.toInt() ?? 0,
      totalStudyMinutes: parsedMinutes,
      streakDays: (json['streak_days'] as num?)?.toInt(),
    );
  }
}

@immutable
class ProfileSettings {
  const ProfileSettings({
    this.themeMode = ThemeMode.system,
    this.dailyGoalMinutes = 30,
    this.reminderEnabled = false,
    this.reminderTime = '20:00',
    this.languageCode = 'vi',
  });

  final ThemeMode themeMode;
  final int dailyGoalMinutes;
  final bool reminderEnabled;
  final String reminderTime;
  final String languageCode;

  bool get isEnglish => languageCode == 'en';

  String get languageLabel => isEnglish ? 'English' : 'Tiếng Việt';

  String get themeModeLabel => themeModeLabelFor(isEnglish: isEnglish);

  String themeModeLabelFor({required bool isEnglish}) {
    return switch (themeMode) {
      ThemeMode.light => isEnglish ? 'Light' : 'Sáng',
      ThemeMode.dark => isEnglish ? 'Dark' : 'Tối',
      ThemeMode.system => isEnglish ? 'System' : 'Theo hệ thống',
    };
  }

  ProfileSettings copyWith({
    ThemeMode? themeMode,
    int? dailyGoalMinutes,
    bool? reminderEnabled,
    String? reminderTime,
    String? languageCode,
  }) {
    return ProfileSettings(
      themeMode: themeMode ?? this.themeMode,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      languageCode: languageCode ?? this.languageCode,
    );
  }
}
