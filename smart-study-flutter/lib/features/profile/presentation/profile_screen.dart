import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/designsystem/designsystem.dart';
import '../data/profile_models.dart';
import 'profile_events.dart';
import 'profile_ui_state.dart';
import 'profile_view_model.dart';

/// Profile & Settings screen backed by [ProfileViewModel].
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  StreamSubscription<ProfileEvent>? _eventSubscription;

  @override
  void initState() {
    super.initState();
    final vm = ref.read(profileViewModelProvider.notifier);
    _eventSubscription = vm.events.listen(_handleEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      vm.ensureLoaded();
    });
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    super.dispose();
  }

  void _handleEvent(ProfileEvent event) {
    if (!mounted) return;
    switch (event) {
      case ShowProfileMessage(:final message, :final isError):
        final colorScheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: isError ? colorScheme.error : null,
            ),
          );
    }
  }

  Future<void> _confirmLogout() async {
    final isEn = ref.read(profileViewModelProvider).settings.isEnglish;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Text(isEn ? 'Log out' : 'Đăng xuất'),
          content: Text(
            isEn
                ? 'Are you sure you want to log out of this device? '
                    'Your current session and local cache will be cleared.'
                : 'Bạn có chắc muốn đăng xuất khỏi thiết bị này? '
                    'Toàn bộ dữ liệu phiên và bộ nhớ tạm sẽ được xóa khỏi máy.',
          ),
          actions: <Widget>[
            TextButton(
              key: const ValueKey('logout_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
              ),
              child: Text(isEn ? 'Cancel' : 'Hủy'),
            ),
            FilledButton(
              key: const ValueKey('logout_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              child: Text(isEn ? 'Log out' : 'Đăng xuất'),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      await ref.read(profileViewModelProvider.notifier).logout();
    }
  }

  Future<void> _pickDailyGoal(int currentMinutes) async {
    final isEn = ref.read(profileViewModelProvider).settings.isEnglish;
    const presets = <int>[15, 30, 45, 60, 90];
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                isEn ? 'Daily study goal' : 'Mục tiêu học tập mỗi ngày',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final minutes in presets)
                ListTile(
                  key: ValueKey('profile_goal_option_$minutes'),
                  minVerticalPadding: AppSpacing.sm,
                  title: Text(
                    isEn ? '$minutes min / day' : '$minutes phút / ngày',
                  ),
                  trailing: currentMinutes == minutes
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: Theme.of(sheetContext).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(minutes),
                ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      await ref
          .read(profileViewModelProvider.notifier)
          .setDailyGoalMinutes(selected);
    }
  }

  Future<void> _pickReminderTime(String currentTime) async {
    final isEn = ref.read(profileViewModelProvider).settings.isEnglish;
    const times = <String>['07:00', '12:00', '19:00', '20:00', '21:30'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                isEn ? 'Select reminder time' : 'Chọn giờ nhắc học',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final time in times)
                ListTile(
                  key: ValueKey('profile_time_option_$time'),
                  minVerticalPadding: AppSpacing.sm,
                  title: Text(time),
                  trailing: currentTime == time
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: Theme.of(sheetContext).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(time),
                ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      await ref
          .read(profileViewModelProvider.notifier)
          .setReminderTime(selected);
    }
  }

  Future<void> _pickLanguage(String currentCode) async {
    final isEn = currentCode == 'en';
    const options = <({String code, String label})>[
      (code: 'vi', label: 'Tiếng Việt'),
      (code: 'en', label: 'English'),
    ];
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                isEn ? 'Display language' : 'Ngôn ngữ hiển thị',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final item in options)
                ListTile(
                  key: ValueKey('profile_language_option_${item.code}'),
                  minVerticalPadding: AppSpacing.sm,
                  title: Text(item.label),
                  trailing: currentCode == item.code
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: Theme.of(sheetContext).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(item.code),
                ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      await ref
          .read(profileViewModelProvider.notifier)
          .setLanguageCode(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(profileViewModelProvider);
    final vm = ref.read(profileViewModelProvider.notifier);

    return ProfileView(
      uiState: uiState,
      onRefresh: vm.refresh,
      onThemeModeChanged: vm.setThemeMode,
      onPickDailyGoal: () => _pickDailyGoal(uiState.settings.dailyGoalMinutes),
      onReminderToggled: vm.setReminderEnabled,
      onPickReminderTime: () =>
          _pickReminderTime(uiState.settings.reminderTime),
      onPickLanguage: () => _pickLanguage(uiState.settings.languageCode),
      onLogoutPressed: _confirmLogout,
    );
  }
}

/// Stateless presentation widget for the Profile & Settings tab.
class ProfileView extends StatelessWidget {
  const ProfileView({
    required this.uiState,
    required this.onRefresh,
    required this.onThemeModeChanged,
    required this.onPickDailyGoal,
    required this.onReminderToggled,
    required this.onPickReminderTime,
    required this.onPickLanguage,
    required this.onLogoutPressed,
    super.key,
  });

  final ProfileUiState uiState;
  final Future<void> Function() onRefresh;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback onPickDailyGoal;
  final ValueChanged<bool> onReminderToggled;
  final VoidCallback onPickReminderTime;
  final VoidCallback onPickLanguage;
  final VoidCallback onLogoutPressed;

  @override
  Widget build(BuildContext context) {
    final isEn = uiState.settings.isEnglish;
    return Scaffold(
      appBar: SmartStudyTopBar(
        title: isEn ? 'Profile' : 'Cá nhân',
        subtitle: isEn ? 'Profile & settings' : 'Hồ sơ và cài đặt',
        actions: <Widget>[
          IconButton(
            tooltip: isEn ? 'Refresh' : 'Làm mới',
            onPressed: uiState.isLoading ? null : onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _buildBody(context, isEn),
      ),
    );
  }

  Widget _buildBody(BuildContext context, bool isEn) {
    if (uiState.isLoading && uiState.user == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: LoadingSkeletonList(itemCount: 4, itemHeight: 96),
      );
    }

    if (uiState.errorMessage != null && uiState.user == null) {
      return ErrorRetryView(
        message: uiState.errorMessage!,
        onRetry: onRefresh,
      );
    }

    if (uiState.user == null) {
      return EmptyStateView(
        icon: Icons.person_outline_rounded,
        title: isEn ? 'No account information' : 'Chưa có thông tin tài khoản',
        description: isEn
            ? 'Please reload or sign in again to view your profile.'
            : 'Vui lòng tải lại hoặc đăng nhập lại để xem hồ sơ.',
        actionLabel: isEn ? 'Reload' : 'Tải lại',
        onAction: onRefresh,
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final settings = uiState.settings;
    final stats = uiState.stats;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.listBottomPadding,
        ),
        children: <Widget>[
          _AccountHeaderCard(uiState: uiState),
          const SizedBox(height: AppSpacing.lg),
          _ProfileStatsSection(stats: stats, isEnglish: isEn),
          const SizedBox(height: AppSpacing.xl),
          Text(
            isEn ? 'Appearance' : 'Giao diện',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          SmartStudyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.palette_outlined,
                      size: AppIconSize.md,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isEn ? 'Theme mode' : 'Chế độ hiển thị',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            settings.themeModeLabel,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    ChoiceChip(
                      key: const ValueKey('profile_theme_light'),
                      avatar: const Icon(Icons.light_mode_rounded, size: 18),
                      label: Text(isEn ? 'Light' : 'Sáng'),
                      selected: settings.themeMode == ThemeMode.light,
                      onSelected: (selected) {
                        if (selected && settings.themeMode != ThemeMode.light) {
                          onThemeModeChanged(ThemeMode.light);
                        }
                      },
                    ),
                    ChoiceChip(
                      key: const ValueKey('profile_theme_dark'),
                      avatar: const Icon(Icons.dark_mode_rounded, size: 18),
                      label: Text(isEn ? 'Dark' : 'Tối'),
                      selected: settings.themeMode == ThemeMode.dark,
                      onSelected: (selected) {
                        if (selected && settings.themeMode != ThemeMode.dark) {
                          onThemeModeChanged(ThemeMode.dark);
                        }
                      },
                    ),
                    ChoiceChip(
                      key: const ValueKey('profile_theme_system'),
                      avatar: const Icon(
                        Icons.brightness_auto_rounded,
                        size: 18,
                      ),
                      label: Text(isEn ? 'System' : 'Hệ thống'),
                      selected: settings.themeMode == ThemeMode.system,
                      onSelected: (selected) {
                        if (selected &&
                            settings.themeMode != ThemeMode.system) {
                          onThemeModeChanged(ThemeMode.system);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            isEn ? 'Study settings' : 'Cài đặt học tập',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          SmartStudyCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                ListTile(
                  key: const ValueKey('profile_goal_tile'),
                  minVerticalPadding: AppSpacing.md,
                  leading: Icon(
                    Icons.flag_outlined,
                    color: colorScheme.primary,
                  ),
                  title: Text(isEn ? 'Daily study goal' : 'Mục tiêu học tập'),
                  subtitle: Text(
                    isEn
                        ? '${settings.dailyGoalMinutes} min / day'
                        : '${settings.dailyGoalMinutes} phút / ngày',
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onTap: onPickDailyGoal,
                ),
                Divider(height: 1, color: colorScheme.outlineVariant),
                SwitchListTile(
                  key: const ValueKey('profile_reminder_switch'),
                  secondary: Icon(
                    Icons.notifications_outlined,
                    color: colorScheme.primary,
                  ),
                  title: Text(isEn ? 'Study reminder' : 'Nhắc nhở học tập'),
                  subtitle: Text(
                    settings.reminderEnabled
                        ? (isEn
                            ? 'Daily reminder at ${settings.reminderTime}'
                            : 'Nhắc hàng ngày lúc ${settings.reminderTime}')
                        : (isEn ? 'Off' : 'Đang tắt'),
                  ),
                  value: settings.reminderEnabled,
                  onChanged: onReminderToggled,
                ),
                if (settings.reminderEnabled) ...<Widget>[
                  Divider(height: 1, color: colorScheme.outlineVariant),
                  ListTile(
                    key: const ValueKey('profile_reminder_time_tile'),
                    minVerticalPadding: AppSpacing.md,
                    leading: Icon(
                      Icons.schedule_rounded,
                      color: colorScheme.primary,
                    ),
                    title: Text(isEn ? 'Reminder time' : 'Giờ nhắc học'),
                    subtitle: Text(settings.reminderTime),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onTap: onPickReminderTime,
                  ),
                ],
                Divider(height: 1, color: colorScheme.outlineVariant),
                ListTile(
                  key: const ValueKey('profile_language_tile'),
                  minVerticalPadding: AppSpacing.md,
                  leading: Icon(
                    Icons.language_rounded,
                    color: colorScheme.primary,
                  ),
                  title: Text(isEn ? 'Language' : 'Ngôn ngữ'),
                  subtitle: Text(settings.languageLabel),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onTap: onPickLanguage,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            key: const ValueKey('profile_logout_button'),
            onPressed: uiState.isLoggingOut ? null : onLogoutPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSpacing.minTouchTarget),
              foregroundColor: colorScheme.error,
              side: BorderSide(color: colorScheme.error),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            icon: uiState.isLoggingOut
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.error,
                    ),
                  )
                : const Icon(Icons.logout_rounded),
            label: Text(
              uiState.isLoggingOut
                  ? (isEn ? 'Logging out...' : 'Đang đăng xuất...')
                  : (isEn ? 'Log out' : 'Đăng xuất'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountHeaderCard extends StatelessWidget {
  const _AccountHeaderCard({required this.uiState});

  final ProfileUiState uiState;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SmartStudyCard(
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 28,
            backgroundColor: colorScheme.primaryContainer,
            foregroundColor: colorScheme.primary,
            child: Text(
              uiState.initials,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  uiState.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  uiState.displayEmail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatsSection extends StatelessWidget {
  const _ProfileStatsSection({
    required this.stats,
    required this.isEnglish,
  });

  final ProfileStats? stats;
  final bool isEnglish;

  @override
  Widget build(BuildContext context) {
    final fallback = isEnglish ? 'No data yet' : 'Chưa có dữ liệu';
    final studyHours =
        stats?.formattedStudyHoursFor(isEnglish: isEnglish) ?? fallback;
    final documents = stats?.formattedDocuments ?? fallback;
    final streak = stats?.formattedStreakFor(isEnglish: isEnglish) ?? fallback;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 340;
        final items = <Widget>[
          _StatMetricCard(
            key: const ValueKey('profile_stat_hours'),
            icon: Icons.schedule_rounded,
            label: isEnglish ? 'Study time' : 'Tổng giờ học',
            value: studyHours,
          ),
          _StatMetricCard(
            key: const ValueKey('profile_stat_documents'),
            icon: Icons.description_outlined,
            label: isEnglish ? 'Documents' : 'Tài liệu',
            value: documents,
          ),
          _StatMetricCard(
            key: const ValueKey('profile_stat_streak'),
            icon: Icons.local_fire_department_rounded,
            label: isEnglish ? 'Streak' : 'Chuỗi ngày',
            value: streak,
          ),
        ];

        if (isCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < items.length; i++) ...<Widget>[
                items[i],
                if (i < items.length - 1) const SizedBox(height: AppSpacing.sm),
              ],
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: items[0]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: items[1]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: items[2]),
            ],
          ),
        );
      },
    );
  }
}

class _StatMetricCard extends StatelessWidget {
  const _StatMetricCard({
    required this.icon,
    required this.label,
    required this.value,
    super.key,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SmartStudyCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Icon(
            icon,
            size: AppIconSize.md,
            color: colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
