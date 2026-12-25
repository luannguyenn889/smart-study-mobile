import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../data/quiz_models.dart';
import '../data/quiz_repository.dart';
import 'quiz_events.dart';
import 'quiz_ui_state.dart';

class QuizPlayViewModel
    extends AutoDisposeFamilyNotifier<QuizPlayUiState, String> {
  final EventController<QuizPlayEvent> _events =
      EventController<QuizPlayEvent>();

  Timer? _timer;
  bool _initialized = false;

  Stream<QuizPlayEvent> get events => _events.stream;

  @override
  QuizPlayUiState build(String arg) {
    ref.onDispose(() {
      _timer?.cancel();
      _events.dispose();
    });
    return const QuizPlayUiState();
  }

  Future<void> initialize({QuizModel? initialQuiz}) async {
    if (_initialized) return;
    _initialized = true;

    if (initialQuiz != null) {
      state = state.copyWith(
        quiz: initialQuiz,
        isLoading: false,
        currentIndex: 0,
        selectedAnswers: const <String, int>{},
        elapsedSeconds: 0,
        clearLoadError: true,
        clearSubmitError: true,
      );
      _startTimer();
      return;
    }

    await reload();
  }

  Future<void> reload() async {
    final genAtStart = ref.read(sessionControllerProvider).sessionGeneration;
    state = state.copyWith(isLoading: true, clearLoadError: true);

    final result = await ref.read(quizRepositoryProvider).getQuiz(arg);
    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    switch (result) {
      case Success<QuizModel>(:final data):
        state = state.copyWith(
          isLoading: false,
          quiz: data,
          currentIndex: 0,
          selectedAnswers: const <String, int>{},
          elapsedSeconds: 0,
          clearLoadError: true,
        );
        _startTimer();
      case Failure<QuizModel>(:final error):
        state = state.copyWith(
          isLoading: false,
          loadError: error.message,
        );
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.isSubmitting) return;
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });
  }

  void tickSecondForTest() {
    if (!state.isSubmitting) {
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    }
  }

  void selectOption(int optionIndex) {
    final question = state.currentQuestion;
    if (question == null || state.isSubmitting) return;
    if (optionIndex < 0 || optionIndex >= question.options.length) return;

    final updated = Map<String, int>.from(state.selectedAnswers)
      ..[question.id] = optionIndex;

    state = state.copyWith(
      selectedAnswers: updated,
      clearSubmitError: true,
    );
  }

  void nextQuestion() {
    if (state.isLastQuestion) return;
    state = state.copyWith(currentIndex: state.currentIndex + 1);
  }

  void previousQuestion() {
    if (state.isFirstQuestion) return;
    state = state.copyWith(currentIndex: state.currentIndex - 1);
  }

  void jumpToQuestion(int index) {
    if (index < 0 || index >= state.totalQuestions) return;
    state = state.copyWith(currentIndex: index);
  }

  Future<void> submit() async {
    final quiz = state.quiz;
    if (quiz == null || state.isSubmitting) return;

    final genAtStart = ref.read(sessionControllerProvider).sessionGeneration;
    state = state.copyWith(isSubmitting: true, clearSubmitError: true);

    final answers = state.selectedAnswers.entries
        .map(
          (entry) => QuizSubmitAnswer(
            questionId: entry.key,
            selectedIndex: entry.value,
          ),
        )
        .toList(growable: false);

    final result = await ref.read(quizRepositoryProvider).submitQuiz(
          quizId: quiz.id,
          answers: answers,
        );

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    switch (result) {
      case Success<QuizSubmitResultModel>(:final data):
        _timer?.cancel();
        state = state.copyWith(isSubmitting: false);
        _events.emit(
          NavigateToQuizResult(
            QuizResultArgs(
              quiz: quiz,
              result: data,
              elapsedSeconds: state.elapsedSeconds,
            ),
          ),
        );
      case Failure<QuizSubmitResultModel>(:final error):
        state = state.copyWith(
          isSubmitting: false,
          submitError: error.message,
        );
        _events.emit(
          ShowQuizPlayMessage(message: error.message, isError: true),
        );
    }
  }
}

final quizPlayViewModelProvider = AutoDisposeNotifierProviderFamily<
    QuizPlayViewModel, QuizPlayUiState, String>(
  QuizPlayViewModel.new,
);
