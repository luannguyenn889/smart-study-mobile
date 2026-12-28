import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../data/progress_models.dart';
import '../data/progress_repository.dart';
import 'progress_event.dart';
import 'progress_ui_state.dart';

/// ViewModel cho màn hình Tiến độ học tập (MVVM + UDF).
/// Không giữ `BuildContext`, cô lập dữ liệu theo tài khoản và `sessionGeneration`.
class ProgressViewModel extends AutoDisposeNotifier<ProgressUiState> {
  final EventController<ProgressEvent> _events =
      EventController<ProgressEvent>();

  String? _userId;
  int _sessionGeneration = -1;

  Stream<ProgressEvent> get events => _events.stream;

  ProgressRepository get _repository => ref.read(progressRepositoryProvider);

  @override
  ProgressUiState build() {
    ref.onDispose(_events.dispose);
    Future<void>.microtask(load);
    return const ProgressUiState();
  }

  /// Đọc cache cục bộ trước cho nhanh, sau đó gọi `GET /api/v1/progress/summary`.
  Future<void> load() async {
    final session = ref.read(sessionControllerProvider);
    if (!session.isAuthenticated || session.user == null) {
      _userId = null;
      _sessionGeneration = -1;
      state = const ProgressUiState();
      return;
    }

    final userId = session.user!.id;
    final generation = session.sessionGeneration;

    if (_userId != null && _userId != userId) {
      state = const ProgressUiState();
    }
    _userId = userId;
    _sessionGeneration = generation;

    state = state.copyWith(isLoading: !state.hasLoaded, clearError: true);

    final cached = await _repository.readCached(userId);
    if (!_isCurrentSession(userId, generation)) return;
    if (cached != null) {
      state = state.copyWith(summary: cached, hasLoaded: true);
    }

    final result = await _repository.refresh(userId);
    if (!_isCurrentSession(userId, generation)) return;

    switch (result) {
      case Success<ProgressSummaryModel>(:final data):
        state = state.copyWith(
          summary: data,
          isLoading: false,
          hasLoaded: true,
          clearError: true,
        );
      case Failure<ProgressSummaryModel>(:final error):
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

  void onPracticeWeakTopicWithQuiz(WeakTopicItem item) {
    _events.emit(
      PracticeWeakTopicQuizEvent(
        topic: item.topic,
        courseId: item.courseId,
      ),
    );
  }

  void onPracticeWeakTopicWithTutor(WeakTopicItem item) {
    _events.emit(
      PracticeWeakTopicTutorEvent(
        topic: item.topic,
        courseId: item.courseId,
      ),
    );
  }
}

final progressViewModelProvider =
    AutoDisposeNotifierProvider<ProgressViewModel, ProgressUiState>(
      ProgressViewModel.new,
    );
