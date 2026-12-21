import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../presentation/login_screen.dart';
import '../presentation/onboarding_screen.dart';
import '../presentation/register_screen.dart';

/// Route paths for the `auth` feature.
abstract final class AuthRoutes {
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';

  static String loginWithEmail(String email) {
    final encoded = Uri.encodeQueryComponent(email);
    return '$login?email=$encoded';
  }

  static bool isAuthPath(String location) {
    return location == onboarding ||
        location == login ||
        location == register;
  }
}

/// Nested routes for Onboarding, Login, and Register.
List<RouteBase> buildAuthRoutes({
  required VoidCallback onAuthenticated,
}) {
  return <RouteBase>[
    GoRoute(
      path: AuthRoutes.onboarding,
      builder: (context, state) => OnboardingScreen(
        onGetStarted: () => context.go(AuthRoutes.register),
        onLogin: () => context.go(AuthRoutes.login),
      ),
    ),
    GoRoute(
      path: AuthRoutes.login,
      builder: (context, state) => LoginScreen(
        initialEmail: state.uri.queryParameters['email'],
        onNavigateToRegister: () => context.push(AuthRoutes.register),
        onLoginSuccess: onAuthenticated,
      ),
    ),
    GoRoute(
      path: AuthRoutes.register,
      builder: (context, state) => RegisterScreen(
        onGoogleLoginSuccess: onAuthenticated,
        onNavigateToLogin: (prefilledEmail) {
          if (prefilledEmail != null && prefilledEmail.isNotEmpty) {
            context.go(AuthRoutes.loginWithEmail(prefilledEmail));
          } else {
            context.go(AuthRoutes.login);
          }
        },
      ),
    ),
  ];
}
