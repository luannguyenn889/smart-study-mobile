import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/designsystem/designsystem.dart';
import '../../courses/navigation/library_routes.dart';
import '../data/quiz_models.dart';
import '../presentation/quiz_hub_screen.dart';
import '../presentation/quiz_play_screen.dart';
import '../presentation/quiz_result_screen.dart';

typedef QuizOpenPdfPageCallback = void Function(
  BuildContext context,
  String documentId,
  int page,
  String excerpt,
);

/// Opens the shared PDF Reader from a quiz citation.
final quizOpenPdfPageProvider = Provider<QuizOpenPdfPageCallback>(
  (ref) => (context, documentId, page, excerpt) {
    context.push<void>(
      LibraryRoutes.readerLocation(
        documentId: documentId,
        page: page,
        excerpt: excerpt,
      ),
    );
  },
);

/// Route paths for the `quiz` feature.
abstract final class QuizRoutes {
  static const String quiz = '/quiz';
  static const String playSegment = 'play/:quizId';
  static const String resultSegment = 'result/:quizId';

  static String playPath(String quizId) => '$quiz/play/$quizId';
  static String resultPath(String quizId) => '$quiz/result/$quizId';

  static String hubWithParams({
    String? courseId,
    String? documentId,
    String? topic,
    int? page,
  }) {
    final params = <String, String>{
      if (courseId != null && courseId.isNotEmpty) 'courseId': courseId,
      if (documentId != null && documentId.isNotEmpty) 'documentId': documentId,
      if (topic != null && topic.trim().isNotEmpty) 'topic': topic.trim(),
      if (page != null && page > 0) 'page': '$page',
    };
    if (params.isEmpty) return quiz;
    return Uri(path: quiz, queryParameters: params).toString();
  }
}

List<RouteBase> buildQuizRoutes() {
  return <RouteBase>[
    GoRoute(
      path: QuizRoutes.quiz,
      builder: (context, state) => QuizHubScreen(
        initialCourseId: state.uri.queryParameters['courseId'],
        initialDocumentId: state.uri.queryParameters['documentId'],
        initialTopic: state.uri.queryParameters['topic'],
        initialPage: int.tryParse(state.uri.queryParameters['page'] ?? ''),
      ),
      routes: <RouteBase>[
        GoRoute(
          path: QuizRoutes.playSegment,
          builder: (context, state) {
            final quizId = state.pathParameters['quizId']!;
            final initialQuiz = state.extra is QuizModel
                ? state.extra as QuizModel
                : null;
            return QuizPlayScreen(quizId: quizId, initialQuiz: initialQuiz);
          },
        ),
        GoRoute(
          path: QuizRoutes.resultSegment,
          builder: (context, state) {
            final args = state.extra;
            if (args is QuizResultArgs) {
              return QuizResultScreen(args: args);
            }
            return Scaffold(
              appBar: const SmartStudyTopBar(title: 'Kết quả trắc nghiệm'),
              body: EmptyStateView(
                icon: Icons.fact_check_outlined,
                title: 'Không có dữ liệu kết quả',
                description: 'Vui lòng chọn hoặc làm lại bài trắc nghiệm từ màn Luyện tập.',
                actionLabel: 'Về Luyện tập',
                onAction: () => context.go(QuizRoutes.quiz),
              ),
            );
          },
        ),
      ],
    ),
  ];
}
