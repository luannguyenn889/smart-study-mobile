import 'package:go_router/go_router.dart';

import '../presentation/dashboard_placeholder_screen.dart';

/// Khai báo route cho feature `dashboard` (TV2).
abstract final class DashboardRoutes {
  static const String home = '/home';
}

List<RouteBase> buildDashboardRoutes() {
  return <RouteBase>[
    GoRoute(
      path: DashboardRoutes.home,
      builder: (context, state) => const DashboardPlaceholderScreen(),
    ),
  ];
}
