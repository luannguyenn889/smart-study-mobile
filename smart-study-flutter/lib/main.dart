import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/navigation/app_router.dart';
import 'core/common/session_controller.dart';
import 'core/designsystem/designsystem.dart';
import 'core/storage/theme_mode_controller.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/google_sign_in_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeFirebaseSafely();
  runApp(const ProviderScope(child: SmartStudyApp()));
}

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
      ref.read(themeModeProvider.notifier).loadSavedThemeMode();
      final authRepo = ref.read(authRepositoryProvider);
      ref
          .read(sessionControllerProvider.notifier)
          .restoreSession(authRepo.getCurrentUser);
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Smart Study',
      debugShowCheckedModeBanner: false,
      theme: SmartStudyTheme.light,
      darkTheme: SmartStudyTheme.dark,
      themeMode: themeMode,
      themeAnimationDuration: Duration.zero,
      routerConfig: router,
    );
  }
}
