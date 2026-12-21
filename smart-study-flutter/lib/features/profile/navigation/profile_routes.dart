import 'package:go_router/go_router.dart';

import '../presentation/profile_screen.dart';

/// Route paths for the `profile` feature.
abstract final class ProfileRoutes {
  static const String profile = '/profile';
}

List<RouteBase> buildProfileRoutes() {
  return <RouteBase>[
    GoRoute(
      path: ProfileRoutes.profile,
      builder: (context, state) => const ProfileScreen(),
    ),
  ];
}
