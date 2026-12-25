import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/common/session_controller.dart';
import '../../core/common/session_state.dart';
import '../../features/auth/navigation/auth_routes.dart';
import '../../features/courses/navigation/library_routes.dart';
import '../../features/dashboard/navigation/dashboard_routes.dart';
import '../../features/flashcards/navigation/flashcards_routes.dart';
import '../../features/profile/navigation/profile_routes.dart';
import '../../features/progress/navigation/progress_routes.dart';
import '../../features/quiz/navigation/quiz_routes.dart';
import '../../features/tutor/navigation/tutor_routes.dart';
import '../../features/tutor/presentation/ai_prep_demo_screen.dart';
import 'app_shell.dart';
import 'route_placeholder_screen.dart';

/// Route mặc định sau khi đăng nhập ở Sprint 1 (mục 6 `sprint-1.md`).
const String kSprint1PostLoginRoute = LibraryRoutes.library;

/// Router gốc quản lý 8 nhóm route theo mô hình Nested Feature Routing:
/// - Ngoài thanh tab: `auth`, `tutor`, `flashcards`
/// - Trong 5 tab: `dashboard`, `library`, `quiz`, `progress`, `profile`
final appRouterProvider = Provider<GoRouter>((ref) {
  final listenable = ref.watch(sessionListenableProvider);

  return GoRouter(
    initialLocation: AuthRoutes.onboarding,
    refreshListenable: listenable,
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = AuthRoutes.isAuthPath(location);

      // Chờ kiểm tra token khi mở app.
      if (session.status == SessionStatus.unknown) {
        return null;
      }

      // Chặn toàn bộ màn riêng tư khi chưa đăng nhập hoặc vừa đăng xuất.
      if (!session.isAuthenticated) {
        return isAuthRoute ? null : AuthRoutes.login;
      }

      // Đã đăng nhập thì đưa thẳng vào Thư viện (Sprint 1).
      if (isAuthRoute) {
        return kSprint1PostLoginRoute;
      }

      return null;
    },
    routes: <RouteBase>[
      // 1. Nhóm `auth` (TV1)
      ...buildAuthRoutes(onAuthenticated: () {}),

      // 2. Nhóm `tutor` (TV4 - khai báo route sẵn cho Sprint 2, giữ màn demo S1)
      GoRoute(
        path: TutorRoutes.root,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'AI Gia sư',
          description: 'Tính năng hỏi đáp RAG theo tài liệu sẽ có ở Sprint 2.',
          icon: Icons.smart_toy_rounded,
        ),
      ),
      GoRoute(
        path: TutorRoutes.demo,
        builder: (context, state) => const AiPrepDemoScreen(),
      ),
      GoRoute(
        path: TutorRoutes.sessions,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'Lịch sử AI Gia sư',
          description: 'Danh sách phiên hỏi đáp sẽ được tích hợp ở Sprint 2.',
          icon: Icons.forum_rounded,
        ),
      ),
      GoRoute(
        path: TutorRoutes.chatPattern,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'Cuộc trò chuyện AI',
          description: 'Màn hình chat theo tài liệu sẽ được tích hợp ở Sprint 2.',
          icon: Icons.chat_bubble_outline_rounded,
        ),
      ),

      // 3. Nhóm `flashcards` (TV4 - khai báo route sẵn cho Sprint 3)
      GoRoute(
        path: FlashcardsRoutes.root,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'Thẻ ghi nhớ',
          description: 'Tính năng tạo và ôn tập Flashcards sẽ có ở Sprint 3.',
          icon: Icons.style_rounded,
        ),
      ),
      GoRoute(
        path: FlashcardsRoutes.review,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'Ôn tập Flashcards',
          description: 'Màn hình lật thẻ SM-2 sẽ được tích hợp ở Sprint 3.',
          icon: Icons.flip_rounded,
        ),
      ),
      GoRoute(
        path: FlashcardsRoutes.summary,
        builder: (context, state) => const RoutePlaceholderScreen(
          title: 'Tổng kết ôn thẻ',
          description: 'Màn hình tổng kết phiên ôn thẻ sẽ có ở Sprint 3.',
          icon: Icons.fact_check_rounded,
        ),
      ),

      // 4–8. Khung 5 tab dùng IndexedStack để giữ state khi chuyển tab.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          // Tab 0: Home (`dashboard` - TV2)
          StatefulShellBranch(routes: buildDashboardRoutes()),
          // Tab 1: Thư viện (`library` - TV3)
          StatefulShellBranch(routes: LibraryRoutes.routes),
          // Tab 2: Luyện tập (`quiz` - TV1)
          StatefulShellBranch(routes: buildQuizRoutes()),
          // Tab 3: Tiến độ (`progress` - TV2)
          StatefulShellBranch(routes: buildProgressRoutes()),
          // Tab 4: Cá nhân (`profile` - TV1)
          StatefulShellBranch(routes: buildProfileRoutes()),
        ],
      ),
    ],
  );
});
