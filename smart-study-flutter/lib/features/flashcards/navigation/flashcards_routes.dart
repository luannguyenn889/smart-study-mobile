import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/models/flashcard_models.dart';
import '../presentation/flashcard_hub_screen.dart';
import '../presentation/flashcard_review_screen.dart';
import '../presentation/flashcard_summary_screen.dart';

/// Callback mở đúng trang nguồn trong PDF Reader của TV3 từ mặt sau thẻ Flashcard.
typedef OnNavigateToFlashcardPdf =
    void Function(
      BuildContext context,
      String documentId,
      int page,
      String? excerpt,
    );

/// Dữ liệu tùy chọn truyền qua `extra` khi mở màn hình ôn tập Flashcards.
@immutable
class FlashcardReviewRouteArgs {
  const FlashcardReviewRouteArgs({
    this.cards,
    this.courseId,
    this.courseTitle,
    this.documentNameById = const <String, String>{},
  });

  final List<FlashcardModel>? cards;
  final String? courseId;
  final String? courseTitle;
  final Map<String, String> documentNameById;
}

/// Khai báo Nested Feature Routing cho domain Flashcards & Spaced Repetition (TV4).
///
/// Bàn giao cho TV2 (Home) và TV1 (Luyện tập) dùng thống nhất.
abstract final class FlashcardsRoutes {
  static const String root = '/flashcards';
  static const String review = '/flashcards/review';
  static const String summary = '/flashcards/summary';

  static String hubPath({String? courseId, String? topic}) {
    final params = <String, String>{
      if (courseId != null && courseId.isNotEmpty) 'courseId': courseId,
      if (topic != null && topic.trim().isNotEmpty) 'topic': topic.trim(),
    };
    if (params.isEmpty) return root;
    return Uri(path: root, queryParameters: params).toString();
  }

  static String reviewPath({String? courseId}) {
    if (courseId == null || courseId.isEmpty) return review;
    return Uri(
      path: review,
      queryParameters: {'courseId': courseId},
    ).toString();
  }
}

List<RouteBase> buildFlashcardsRoutes({
  OnNavigateToFlashcardPdf? onNavigateToPdfReader,
}) {
  return <RouteBase>[
    GoRoute(
      path: FlashcardsRoutes.root,
      builder: (context, state) => FlashcardHubScreen(
        initialCourseId: state.uri.queryParameters['courseId'],
        initialTopic: state.uri.queryParameters['topic'],
      ),
    ),
    GoRoute(
      path: FlashcardsRoutes.review,
      builder: (context, state) {
        final args = state.extra is FlashcardReviewRouteArgs
            ? state.extra as FlashcardReviewRouteArgs
            : null;
        return FlashcardReviewScreen(
          courseId: state.uri.queryParameters['courseId'] ?? args?.courseId,
          routeArgs: args,
          onNavigateToPdfReader: onNavigateToPdfReader,
        );
      },
    ),
    GoRoute(
      path: FlashcardsRoutes.summary,
      builder: (context, state) {
        final summary = state.extra is FlashcardSessionSummary
            ? state.extra as FlashcardSessionSummary
            : null;
        return FlashcardSummaryScreen(summary: summary);
      },
    ),
  ];
}
