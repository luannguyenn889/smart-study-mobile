import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/quiz_models.dart';
import 'quiz_ui_state.dart';

class QuizResultViewModel
    extends AutoDisposeFamilyNotifier<QuizResultUiState, QuizResultArgs> {
  @override
  QuizResultUiState build(QuizResultArgs arg) {
    return QuizResultUiState(
      quiz: arg.quiz,
      result: arg.result,
      elapsedSeconds: arg.elapsedSeconds,
    );
  }

  void setFilter(QuizReviewFilter filter) {
    if (state.filter == filter) return;
    state = state.copyWith(filter: filter);
  }
}

final quizResultViewModelProvider = AutoDisposeNotifierProviderFamily<
    QuizResultViewModel, QuizResultUiState, QuizResultArgs>(
  QuizResultViewModel.new,
);
