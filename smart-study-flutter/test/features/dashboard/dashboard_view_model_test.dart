import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/app_error.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/session_controller.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/dashboard/data/dashboard_repository.dart';
import 'package:smart_study_flutter/features/dashboard/presentation/dashboard_event.dart';
import 'package:smart_study_flutter/features/dashboard/presentation/dashboard_view_model.dart';

import '../../helpers/fakes.dart';

class _FakeDashboardRepository implements DashboardRepository {
  DashboardData cached = const DashboardData();
  Result<DashboardData> refreshResult = const Success<DashboardData>(
    DashboardData(),
  );

  @override
  Future<DashboardData> readCached(String userId) async => cached;

  @override
  Future<Result<DashboardData>> refresh(String userId) async => refreshResult;
}

CourseModel _makeCourse(int index) {
  final time = DateTime.utc(2026, 3, index + 1);
  return CourseModel(
    id: 'course-$index',
    userId: 'user-1',
    name: 'Môn học $index',
    description: 'Mô tả môn $index',
    colorHex: '#0B63CE',
    createdAt: time,
    updatedAt: time,
  );
}

void main() {
  ProviderContainer createContainer(_FakeDashboardRepository repo) {
    final container = ProviderContainer(
      overrides: <Override>[
        dashboardRepositoryProvider.overrideWithValue(repo),
      ],
    );
    container
        .read(sessionControllerProvider.notifier)
        .onAuthenticated(makeTestUser(id: 'user-1', fullName: 'Nguyễn Minh'));
    return container;
  }

  test('loads 0 courses cleanly', () async {
    final repo = _FakeDashboardRepository();
    final container = createContainer(repo);
    addTearDown(container.dispose);

    await container.read(dashboardViewModelProvider.notifier).load();
    final state = container.read(dashboardViewModelProvider);

    expect(state.isLoading, isFalse);
    expect(state.hasLoaded, isTrue);
    expect(state.courses, isEmpty);
    expect(state.recentCourses, isEmpty);
    expect(state.errorMessage, isNull);
  });

  test('loads 1 course and counts documents', () async {
    final repo = _FakeDashboardRepository()
      ..refreshResult = Success<DashboardData>(
        DashboardData(
          courses: <CourseModel>[_makeCourse(1)],
          documentCounts: const <String, int>{'course-1': 3},
        ),
      );
    final container = createContainer(repo);
    addTearDown(container.dispose);

    await container.read(dashboardViewModelProvider.notifier).load();
    final state = container.read(dashboardViewModelProvider);

    expect(state.recentCourses.length, 1);
    expect(state.documentCountFor('course-1'), 3);
  });

  test('caps recentCourses at 3 when user has more than 3 courses', () async {
    final repo = _FakeDashboardRepository()
      ..refreshResult = Success<DashboardData>(
        DashboardData(
          courses: List<CourseModel>.generate(5, _makeCourse),
        ),
      );
    final container = createContainer(repo);
    addTearDown(container.dispose);

    await container.read(dashboardViewModelProvider.notifier).load();
    final state = container.read(dashboardViewModelProvider);

    expect(state.courses.length, 5);
    expect(state.recentCourses.length, 3);
  });

  test('exposes errorMessage when refresh fails', () async {
    final repo = _FakeDashboardRepository()
      ..refreshResult = const Failure<DashboardData>(
        NetworkError(message: 'Mất kết nối mạng'),
      );
    final container = createContainer(repo);
    addTearDown(container.dispose);

    await container.read(dashboardViewModelProvider.notifier).load();
    final state = container.read(dashboardViewModelProvider);

    expect(state.hasLoaded, isTrue);
    expect(state.errorMessage, 'Mất kết nối mạng');
  });

  test('emits one-shot navigation events for Tutor, Quiz, Library, and Course',
      () async {
    final repo = _FakeDashboardRepository();
    final container = createContainer(repo);
    addTearDown(container.dispose);

    final vm = container.read(dashboardViewModelProvider.notifier);
    final received = <DashboardEvent>[];
    final sub = vm.events.listen(received.add);
    addTearDown(sub.cancel);

    vm.onOpenTutor();
    vm.onOpenQuiz();
    vm.onOpenLibrary();
    vm.onOpenCourse('course-42');
    await Future<void>.delayed(Duration.zero);

    expect(received.length, 4);
    expect(received[0], isA<OpenTutorEvent>());
    expect(received[1], isA<OpenQuizEvent>());
    expect(received[2], isA<OpenLibraryEvent>());
    expect((received[3] as OpenCourseDetailEvent).courseId, 'course-42');
  });
}
