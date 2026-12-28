import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/features/progress/data/progress_models.dart';
import 'package:smart_study_flutter/features/progress/presentation/progress_screen.dart';
import 'package:smart_study_flutter/features/progress/presentation/progress_ui_state.dart';

import '../../helpers/widget_test_harness.dart';

const ProgressSummaryModel _summaryWithDuration = ProgressSummaryModel(
  totalCourses: 2,
  totalDocumentsReady: 3,
  totalQuizzesTaken: 6,
  averageQuizScore: 86.5,
  dueFlashcardsCount: 5,
  streakDays: 4,
  totalStudyMinutes: 150,
  totalStudyHours: 2.5,
  timezone: 'Asia/Ho_Chi_Minh',
  weeklyActivity: <DailyActivityItem>[
    DailyActivityItem(date: '2026-12-22', dayLabel: 'T3', studyMinutes: 0),
    DailyActivityItem(date: '2026-12-23', dayLabel: 'T4', studyMinutes: 20),
    DailyActivityItem(date: '2026-12-24', dayLabel: 'T5', studyMinutes: 30),
    DailyActivityItem(date: '2026-12-25', dayLabel: 'T6', studyMinutes: 45),
    DailyActivityItem(date: '2026-12-26', dayLabel: 'T7', studyMinutes: 15),
    DailyActivityItem(date: '2026-12-27', dayLabel: 'CN', studyMinutes: 10),
    DailyActivityItem(date: '2026-12-28', dayLabel: 'T2', studyMinutes: 30),
  ],
  courses: <CourseProgressItem>[
    CourseProgressItem(
      courseId: 'c-1',
      courseName: 'Java OOP',
      documentsReady: 2,
      quizzesTaken: 4,
      averageScore: 88.0,
    ),
  ],
  weakTopics: <WeakTopicItem>[
    WeakTopicItem(
      topic: 'Đa hình & Interface',
      wrongCount: 3,
      courseId: 'c-1',
      courseName: 'Java OOP',
    ),
  ],
);

const ProgressSummaryModel _summaryWithoutDuration = ProgressSummaryModel(
  totalCourses: 1,
  totalDocumentsReady: 1,
  totalQuizzesTaken: 2,
  averageQuizScore: 70.0,
  dueFlashcardsCount: 0,
  streakDays: 1,
  totalStudyMinutes: null,
  totalStudyHours: null,
  timezone: 'Asia/Ho_Chi_Minh',
  weeklyActivity: <DailyActivityItem>[
    DailyActivityItem(
      date: '2026-12-28',
      dayLabel: 'T2',
      studyMinutes: null,
      activitiesCount: 2,
    ),
  ],
);

Future<void> _pumpProgress(
  WidgetTester tester, {
  required Brightness brightness,
  required ProgressUiState uiState,
  bool settle = true,
  Future<void> Function()? onRefresh,
  ValueChanged<WeakTopicItem>? onPracticeQuiz,
  ValueChanged<WeakTopicItem>? onPracticeTutor,
}) async {
  const surfaceSize = Size(360, 800);
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? SmartStudyTheme.dark
          : SmartStudyTheme.light,
      home: MediaQuery(
        data: const MediaQueryData(
          size: surfaceSize,
          textScaler: TextScaler.linear(1.3),
        ),
        child: ProgressContent(
          uiState: uiState,
          onRefresh: onRefresh ?? () async {},
          onPracticeQuiz: onPracticeQuiz ?? (_) {},
          onPracticeTutor: onPracticeTutor ?? (_) {},
        ),
      ),
    ),
  );

  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  for (final brightness in Brightness.values) {
    group('ProgressContent (${brightness.name}, 360dp, 1.3x)', () {
      testWidgets('renders Loading state', (tester) async {
        await _pumpProgress(
          tester,
          brightness: brightness,
          uiState: const ProgressUiState(isLoading: true, hasLoaded: false),
          settle: false,
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(LoadingSkeleton), findsWidgets);
      });

      testWidgets('renders Empty state when user has no activity',
          (tester) async {
        await _pumpProgress(
          tester,
          brightness: brightness,
          uiState: const ProgressUiState(
            hasLoaded: true,
            summary: ProgressSummaryModel(),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Chưa có dữ liệu tiến độ'), findsOneWidget);
      });

      testWidgets('renders Error state and triggers retry', (tester) async {
        var retried = false;
        await _pumpProgress(
          tester,
          brightness: brightness,
          uiState: const ProgressUiState(
            hasLoaded: true,
            errorMessage: 'Không thể kết nối máy chủ.',
          ),
          onRefresh: () async => retried = true,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Không tải được tiến độ'), findsOneWidget);
        await tester.tap(find.text('Thử lại'));
        await tester.pump();
        expect(retried, isTrue);
      });

      testWidgets(
        'renders chart, metrics, and weak topic actions when duration exists',
        (tester) async {
          WeakTopicItem? quizTopic;
          WeakTopicItem? tutorTopic;

          await _pumpProgress(
            tester,
            brightness: brightness,
            uiState: const ProgressUiState(
              hasLoaded: true,
              summary: _summaryWithDuration,
            ),
            onPracticeQuiz: (item) => quizTopic = item,
            onPracticeTutor: (item) => tutorTopic = item,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('4 ngày'), findsOneWidget);
          expect(find.text('86.5%'), findsOneWidget);
          expect(find.text('6 bài'), findsOneWidget);
          expect(
            find.byKey(const ValueKey<String>('weekly_activity_custom_paint')),
            findsOneWidget,
          );

          final quizBtn = find.byKey(
            const ValueKey<String>('weak_topic_practice_quiz_0'),
          );
          await tester.scrollUntilVisible(quizBtn, 200);
          await tester.ensureVisible(quizBtn);
          await tester.pumpAndSettle();
          expectMinTouchTarget(tester, quizBtn);
          await tester.tap(quizBtn);
          await tester.pump();
          expect(quizTopic?.topic, 'Đa hình & Interface');
          expect(quizTopic?.courseId, 'c-1');

          final tutorBtn = find.byKey(
            const ValueKey<String>('weak_topic_practice_tutor_0'),
          );
          await tester.ensureVisible(tutorBtn);
          await tester.pumpAndSettle();
          expectMinTouchTarget(tester, tutorBtn);
          await tester.tap(tutorBtn);
          await tester.pump();
          expect(tutorTopic?.topic, 'Đa hình & Interface');
        },
      );

      testWidgets(
        'shows explicit no-duration message when studyMinutes is null',
        (tester) async {
          await _pumpProgress(
            tester,
            brightness: brightness,
            uiState: const ProgressUiState(
              hasLoaded: true,
              summary: _summaryWithoutDuration,
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Chưa có dữ liệu thời lượng'), findsOneWidget);
          expect(
            find.byKey(const ValueKey<String>('weekly_activity_custom_paint')),
            findsNothing,
          );
        },
      );
    });
  }
}
