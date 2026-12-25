import 'package:go_router/go_router.dart';

import '../presentation/ai_prep_demo_screen.dart';
import '../presentation/tutor_chat_screen.dart';
import '../presentation/tutor_sessions_screen.dart';

/// Khai báo Nested Feature Routing cho domain AI Gia sư (TV4).
abstract final class TutorRoutes {
  static const String root = '/tutor';
  static const String demo = '/tutor/demo';
  static const String sessions = '/tutor/sessions';
  static const String newChat = '/tutor/chat';
  static const String chatPattern = '/tutor/chat/:sessionId';

  static String chatPath(String sessionId, {String? courseId}) {
    final base = '/tutor/chat/$sessionId';
    if (courseId == null || courseId.isEmpty) return base;
    return Uri(path: base, queryParameters: {'courseId': courseId}).toString();
  }

  static String newChatPath({
    String? courseId,
    List<String> documentIds = const [],
    String? prompt,
  }) {
    final params = <String, String>{};
    if (courseId != null && courseId.isNotEmpty) params['courseId'] = courseId;
    if (documentIds.isNotEmpty) params['documentIds'] = documentIds.join(',');
    if (prompt != null && prompt.trim().isNotEmpty) params['prompt'] = prompt;
    return Uri(
      path: newChat,
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }
}

List<RouteBase> buildTutorRoutes({
  OnNavigateToPdfReader? onNavigateToPdfReader,
}) {
  return <RouteBase>[
    GoRoute(
      path: TutorRoutes.root,
      builder: (context, state) => const TutorSessionsScreen(),
    ),
    GoRoute(
      path: TutorRoutes.sessions,
      builder: (context, state) => const TutorSessionsScreen(),
    ),
    GoRoute(
      path: TutorRoutes.newChat,
      builder: (context, state) {
        final rawDocs = state.uri.queryParameters['documentIds'] ?? '';
        final docIds = rawDocs
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
        return TutorChatScreen(
          courseId: state.uri.queryParameters['courseId'],
          documentIds: docIds,
          initialPrompt: state.uri.queryParameters['prompt'],
          onNavigateToPdfReader: onNavigateToPdfReader,
        );
      },
    ),
    GoRoute(
      path: TutorRoutes.chatPattern,
      builder: (context, state) {
        return TutorChatScreen(
          sessionId: state.pathParameters['sessionId'],
          courseId: state.uri.queryParameters['courseId'],
          onNavigateToPdfReader: onNavigateToPdfReader,
        );
      },
    ),
    GoRoute(
      path: TutorRoutes.demo,
      builder: (context, state) => const AiPrepDemoScreen(),
    ),
  ];
}
