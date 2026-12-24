import 'package:go_router/go_router.dart';

import '../presentation/library_screen.dart';

abstract final class LibraryRoutes {
  static const String library = '/library';
  static const String courseDetailsName = 'library-course-details';
  static const String courseDetailsPath = '/library/courses/:courseId';

  static List<RouteBase> get routes => [
        GoRoute(
          path: library,
          builder: (context, state) => const LibraryScreen(),
        ),
        GoRoute(
          name: courseDetailsName,
          path: courseDetailsPath,
          builder: (context, state) => CourseDetailScreen(
            courseId: state.pathParameters['courseId']!,
          ),
        ),
      ];
}
