import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../data/dashboard_repository.dart';
import 'dashboard_event.dart';
import 'dashboard_ui_state.dart';

/// ViewModel cho màn Trang chủ học tập (MVVM + UDF).
/// Không giữ `BuildContext`, mọi thao tác điều hướng đều phát qua `events`.
class DashboardViewModel extends AutoDisposeNotifier<DashboardUiState> {
  final EventController<DashboardEvent> _events =
      EventController<DashboardEvent>();

  String? _userId;
  int _sessionGeneration = -1;

  Stream<DashboardEvent> get events => _events.stream;

  DashboardRepository get _repository => ref.read(dashboardRepositoryProvider);

  @override
  DashboardUiState build() {
    ref.onDispose(_events.dispose);
    Future<void>.microtask(load);
    return const DashboardUiState();
  }

  /// Tải dữ liệu từ cache cục bộ trước, sau đó làm mới từ API thật.
  Future<void> load() async {
    final session = ref.read(sessionControllerProvider);
    if (!session.isAuthenticated || session.user == null) {
      _userId = null;
      _sessionGeneration = -1;
      state = const DashboardUiState();
      return;
    }

    final userId = session.user!.id;
    final generation = session.sessionGeneration;

    if (_userId != null && _userId != userId) {
      state = const DashboardUiState(isLoading: true);
    }
    _userId = userId;
    _sessionGeneration = generation;

    state = state.copyWith(isLoading: !state.hasLoaded, clearError: true);

    final cached = await _repository.readCached(userId);
    if (!_isCurrentSession(userId, generation)) return;
    if (cached.courses.isNotEmpty || cached.progressSummary != null) {
      state = state.copyWith(
        courses: cached.courses,
        documentCounts: cached.documentCounts,
        progressSummary: cached.progressSummary,
        dueFlashcardsCount: cached.dueFlashcardsCount,
        hasLoaded: true,
      );
    }

    final result = await _repository.refresh(userId);
    if (!_isCurrentSession(userId, generation)) return;

    switch (result) {
      case Success<DashboardData>(:final data):
        state = state.copyWith(
          courses: data.courses,
          documentCounts: data.documentCounts,
          progressSummary: data.progressSummary,
          dueFlashcardsCount: data.dueFlashcardsCount,
          isLoading: false,
          hasLoaded: true,
          clearError: true,
        );
      case Failure<DashboardData>(:final error):
        state = state.copyWith(
          isLoading: false,
          hasLoaded: true,
          errorMessage: error.message,
        );
    }
  }

  bool _isCurrentSession(String userId, int generation) {
    final session = ref.read(sessionControllerProvider);
    return session.isAuthenticated &&
        session.user?.id == userId &&
        session.sessionGeneration == generation &&
        _sessionGeneration == generation;
  }

  void onOpenTutor() => _events.emit(const OpenTutorEvent());
  void onOpenQuiz() => _events.emit(const OpenQuizEvent());
  void onOpenLibrary() => _events.emit(const OpenLibraryEvent());
  void onOpenFlashcards() => _events.emit(const OpenFlashcardsEvent());
  void onOpenProgress() => _events.emit(const OpenProgressEvent());
  void onOpenCourse(String courseId) =>
      _events.emit(OpenCourseDetailEvent(courseId));
}

final dashboardViewModelProvider =
    AutoDisposeNotifierProvider<DashboardViewModel, DashboardUiState>(
      DashboardViewModel.new,
    );
