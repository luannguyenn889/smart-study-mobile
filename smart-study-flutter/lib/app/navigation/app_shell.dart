import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/courses/presentation/library_view_model.dart';
import '../../features/dashboard/presentation/dashboard_view_model.dart';
import '../../features/progress/presentation/progress_view_model.dart';
import '../../features/tutor/navigation/tutor_routes.dart';

/// Khung điều hướng chính gồm Bottom `NavigationBar` 5 tab:
/// `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân`.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Chỉ số các tab cần tải lại dữ liệu khi chuyển sang.
  static const int homeTabIndex = 0;
  static const int libraryTabIndex = 1;
  static const int progressTabIndex = 3;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late int _currentBranchIndex;

  @override
  void initState() {
    super.initState();
    _currentBranchIndex = widget.navigationShell.currentIndex;
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentIndex = widget.navigationShell.currentIndex;
    final previousIndex = _currentBranchIndex;
    _currentBranchIndex = currentIndex;
    if (previousIndex == currentIndex) return;

    // Làm mới danh sách môn trên Trang chủ khi quay lại tab Home.
    if (currentIndex == AppShell.homeTabIndex) {
      Future<void>.microtask(() {
        if (!mounted) return;
        unawaited(ref.read(dashboardViewModelProvider.notifier).load());
      });
    }

    // Làm mới tiến độ học tập khi chuyển sang tab Tiến độ.
    if (currentIndex == AppShell.progressTabIndex) {
      Future<void>.microtask(() {
        if (!mounted) return;
        unawaited(ref.read(progressViewModelProvider.notifier).load());
      });
    }

    // Tải lại hoặc tạm dừng polling tài liệu của TV3 khi vào/rời tab Thư viện.
    if (currentIndex == AppShell.libraryTabIndex) {
      Future<void>.microtask(() {
        if (!mounted) return;
        unawaited(ref.read(libraryViewModelProvider.notifier).load());
      });
    } else if (previousIndex == AppShell.libraryTabIndex) {
      ref.read(libraryViewModelProvider.notifier).pausePolling();
    }
  }

  void _onSelectTab(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final aiTutorFab = FloatingActionButton.extended(
      key: const ValueKey('app_shell_ai_tutor_fab'),
      heroTag: 'app_shell_ai_tutor_fab',
      tooltip: 'Mở AI Gia sư',
      backgroundColor: colorScheme.primaryContainer,
      foregroundColor: colorScheme.onPrimaryContainer,
      onPressed: () => context.push(TutorRoutes.root),
      icon: const Icon(Icons.auto_awesome_rounded),
      label: const Text('AI Gia sư'),
    );

    return Scaffold(
      body: widget.navigationShell,
      floatingActionButton:
          widget.navigationShell.currentIndex == AppShell.libraryTabIndex
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 72),
                  child: aiTutorFab,
                )
              : aiTutorFab,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: widget.navigationShell.currentIndex,
            onDestinationSelected: _onSelectTab,
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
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
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Tiến độ',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Cá nhân',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
