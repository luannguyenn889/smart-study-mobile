import 'package:go_router/go_router.dart';

import '../../reader/presentation/pdf_reader_screen.dart';
import '../presentation/library_screen.dart';

abstract final class LibraryRoutes {
  static const String library = '/library';
  static const String courseDetailsName = 'library-course-details';
  static const String courseDetailsPath = '/library/courses/:courseId';
  static const String readerPath = '/library/documents/:documentId';

  static String readerLocation({
    required String documentId,
    int page = 1,
    String? excerpt,
    String? chunkId,
  }) {
    return Uri(
      path: '/library/documents/$documentId',
      queryParameters: {
        'page': '$page',
        if (excerpt != null && excerpt.isNotEmpty) 'excerpt': excerpt,
        if (chunkId != null && chunkId.isNotEmpty) 'chunkId': chunkId,
      },
    ).toString();
  }

  /// Reader lives on GoRouter's root navigator so it can cover every tab.
  static List<RouteBase> get rootRoutes => [
    GoRoute(
      path: readerPath,
      builder: (context, state) => PdfReaderScreen(
        documentId: state.pathParameters['documentId']!,
        initialPage: int.tryParse(state.uri.queryParameters['page'] ?? '') ?? 1,
        excerpt: state.uri.queryParameters['excerpt'],
        chunkId: state.uri.queryParameters['chunkId'],
      ),
    ),
  ];

  static List<RouteBase> get routes => [
    GoRoute(
      path: library,
      builder: (context, state) => const LibraryScreen(),
      routes: [
        GoRoute(
          name: courseDetailsName,
          path: 'courses/:courseId',
          builder: (context, state) =>
              CourseDetailScreen(courseId: state.pathParameters['courseId']!),
        ),
      ],
    ),
  ];
}
