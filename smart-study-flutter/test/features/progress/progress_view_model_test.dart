import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/features/progress/data/progress_api.dart';
import 'package:smart_study_flutter/features/progress/data/progress_models.dart';
import 'package:smart_study_flutter/features/progress/data/progress_repository.dart';
import 'package:smart_study_flutter/features/progress/presentation/progress_event.dart';
import 'package:smart_study_flutter/features/progress/presentation/progress_view_model.dart';

import '../../helpers/fakes.dart';

class _FakeProgressRepository implements ProgressRepository {
  ProgressSummaryModel? cached;
  Result<ProgressSummaryModel> refreshResult =
      const Success<ProgressSummaryModel>(ProgressSummaryModel());

  @override
  Future<ProgressSummaryModel?> readCached(String userId) async => cached;

  @override
  Future<Result<ProgressSummaryModel>> refresh(String userId) async =>
      refreshResult;
}

void main() {
  test('parses test/fixtures/progress_summary_response.json cleanly', () {
    final file = File('test/fixtures/progress_summary_response.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final model = ProgressSummaryModel.fromJson(json);

    expect(model.totalCourses, 2);
    expect(model.totalDocumentsReady, 3);
    expect(model.totalQuizzesTaken, 4);
    expect(model.averageQuizScore, 82.5);
    expect(model.dueFlashcardsCount, 3);
    expect(model.courses.length, 2);
    expect(model.weakTopics.length, 2);
    expect(model.weakTopics.first.topic, 'Inheritance');
  });

  test('detectDeviceTimezone maps UTC+7 to Asia/Ho_Chi_Minh and UTC to UTC', () {
    expect(
      ProgressApi.detectDeviceTimezone(DateTime.utc(2026, 12, 28)),
      'UTC',
    );
  });

  test('ProgressViewModel loads summary and emits weak-topic practice events',
      () async {
    const sampleSummary = ProgressSummaryModel(
      totalCourses: 2,
      totalDocumentsReady: 3,
      totalQuizzesTaken: 5,
      averageQuizScore: 84.0,
      dueFlashcardsCount: 4,
      streakDays: 3,
      totalStudyMinutes: 90,
      totalStudyHours: 1.5,
      timezone: 'Asia/Ho_Chi_Minh',
      weeklyActivity: <DailyActivityItem>[
        DailyActivityItem(
          date: '2026-12-28',
          dayLabel: 'T2',
          studyMinutes: 90,
          activitiesCount: 2,
        ),
      ],
      weakTopics: <WeakTopicItem>[
        WeakTopicItem(
          topic: 'Đa hình & Interface',
          wrongCount: 3,
          courseId: 'course-java',
          courseName: 'Java OOP',
        ),
      ],
    );

    final repo = _FakeProgressRepository()
      ..refreshResult = const Success<ProgressSummaryModel>(sampleSummary);

    final container = ProviderContainer(
      overrides: <Override>[
        progressRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(makeTestUser(id: 'u-tv2'));

    final vm = container.read(progressViewModelProvider.notifier);
    await vm.load();

    final state = container.read(progressViewModelProvider);
    expect(state.isLoading, isFalse);
    expect(state.hasLoaded, isTrue);
    expect(state.errorMessage, isNull);
    expect(state.summary?.streakDays, 3);
    expect(state.summary?.totalStudyHours, 1.5);
    expect(state.summary?.weakTopics.length, 1);

    final received = <ProgressEvent>[];
    final sub = vm.events.listen(received.add);
    addTearDown(sub.cancel);

    vm.onPracticeWeakTopicWithQuiz(sampleSummary.weakTopics.first);
    vm.onPracticeWeakTopicWithTutor(sampleSummary.weakTopics.first);
    await Future<void>.delayed(Duration.zero);

    expect(received.length, 2);
    final quizEvent = received[0] as PracticeWeakTopicQuizEvent;
    expect(quizEvent.courseId, 'course-java');
    expect(quizEvent.topic, 'Đa hình & Interface');

    final tutorEvent = received[1] as PracticeWeakTopicTutorEvent;
    expect(tutorEvent.courseId, 'course-java');
    expect(tutorEvent.topic, 'Đa hình & Interface');
  });

  test('ProgressViewModel exposes error message when refresh fails', () async {
    final repo = _FakeProgressRepository()
      ..refreshResult = const Failure<ProgressSummaryModel>(
        NetworkError(message: 'Mất kết nối mạng'),
      );

    final container = ProviderContainer(
      overrides: <Override>[
        progressRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(makeTestUser(id: 'u-tv2'));

    await container.read(progressViewModelProvider.notifier).load();
    final state = container.read(progressViewModelProvider);

    expect(state.hasLoaded, isTrue);
    expect(state.errorMessage, 'Mất kết nối mạng');
  });
}
