import 'package:go_router/go_router.dart';

import '../presentation/progress_placeholder_screen.dart';

/// Khai báo route cho feature `progress` (TV2).
abstract final class ProgressRoutes {
  static const String progress = '/progress';
}

List<RouteBase> buildProgressRoutes() {
  return <RouteBase>[
    GoRoute(
      path: ProgressRoutes.progress,
      builder: (context, state) => const ProgressPlaceholderScreen(),
    ),
  ];
}
