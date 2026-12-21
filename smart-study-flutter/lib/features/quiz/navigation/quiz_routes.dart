import 'package:go_router/go_router.dart';

import '../presentation/quiz_placeholder_screen.dart';

/// Route paths for the `quiz` feature.
abstract final class QuizRoutes {
  static const String quiz = '/quiz';
}

List<RouteBase> buildQuizRoutes() {
  return <RouteBase>[
    GoRoute(
      path: QuizRoutes.quiz,
      builder: (context, state) => const QuizPlaceholderScreen(),
    ),
  ];
}
