import '../data/quiz_models.dart';

sealed class QuizConfigEvent {
  const QuizConfigEvent();
}

final class NavigateToQuizPlay extends QuizConfigEvent {
  const NavigateToQuizPlay(this.quiz);
  final QuizModel quiz;
}

final class ShowQuizConfigMessage extends QuizConfigEvent {
  const ShowQuizConfigMessage({
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;
}

sealed class QuizPlayEvent {
  const QuizPlayEvent();
}

final class NavigateToQuizResult extends QuizPlayEvent {
  const NavigateToQuizResult(this.args);
  final QuizResultArgs args;
}

final class ShowQuizPlayMessage extends QuizPlayEvent {
  const ShowQuizPlayMessage({
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;
}
