import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/common/session_controller.dart';
import 'core/common/session_state.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/google_sign_in_service.dart';
import 'features/auth/navigation/auth_routes.dart';
import 'features/profile/navigation/profile_routes.dart';
import 'features/profile/presentation/profile_screen.dart';
import 'features/quiz/navigation/quiz_routes.dart';
import 'features/quiz/presentation/quiz_placeholder_screen.dart';

// Temporary post-login route until the full AppRouter is wired.
const String _libraryDemoRoute = '/library';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeFirebaseSafely();
  runApp(
    const ProviderScope(
      child: SmartStudyApp(),
    ),
  );
}

final _tempRouterProvider = Provider<GoRouter>((ref) {
  final listenable = ref.watch(sessionListenableProvider);

  return GoRouter(
    initialLocation: AuthRoutes.onboarding,
    refreshListenable: listenable,
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = AuthRoutes.isAuthPath(location);

      if (session.status == SessionStatus.unknown) {
        return null;
      }

      if (!session.isAuthenticated) {
        return isAuthRoute ? null : AuthRoutes.login;
      }

      if (isAuthRoute) {
        return _libraryDemoRoute;
      }

      return null;
    },
    routes: <RouteBase>[
      ...buildAuthRoutes(
        onAuthenticated: () {},
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _TempDemoShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: _libraryDemoRoute,
                builder: (context, state) => const _TempLibraryPlaceholder(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: QuizRoutes.quiz,
                builder: (context, state) => const QuizPlaceholderScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: ProfileRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class SmartStudyApp extends ConsumerStatefulWidget {
  const SmartStudyApp({super.key});

  @override
  ConsumerState<SmartStudyApp> createState() => _SmartStudyAppState();
}

class _SmartStudyAppState extends ConsumerState<SmartStudyApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final authRepo = ref.read(authRepositoryProvider);
      ref
          .read(sessionControllerProvider.notifier)
          .restoreSession(authRepo.getCurrentUser);
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(_tempRouterProvider);

    // TODO: Replace temporary ColorScheme seeds with SmartStudyTheme.
    return MaterialApp.router(
      title: 'Smart Study',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B63CE),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF60A5FA),
          brightness: Brightness.dark,
        ),
      ),
      routerConfig: router,
    );
  }
}

// TODO: Replace temporary 3-tab shell with the full 5-tab NavigationBar.
class _TempDemoShell extends StatelessWidget {
  const _TempDemoShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            selectedIcon: Icon(Icons.library_books_rounded),
            label: 'Thư viện',
          ),
          NavigationDestination(
            icon: Icon(Icons.quiz_outlined),
            selectedIcon: Icon(Icons.quiz_rounded),
            label: 'Luyện tập',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }
}

class _TempLibraryPlaceholder extends StatelessWidget {
  const _TempLibraryPlaceholder();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Thư viện')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.library_books_rounded,
                    size: 36,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Thư viện của tôi',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Danh sách môn học và tài liệu PDF sẽ hiển thị tại đây.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
