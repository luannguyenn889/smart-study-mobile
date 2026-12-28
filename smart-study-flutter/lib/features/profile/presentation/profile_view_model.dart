import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../../../core/storage/theme_mode_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../auth/data/google_sign_in_service.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';
import 'profile_events.dart';
import 'profile_ui_state.dart';

class ProfileViewModel extends AutoDisposeNotifier<ProfileUiState> {
  final EventController<ProfileEvent> _events = EventController<ProfileEvent>();
  bool _loaded = false;

  Stream<ProfileEvent> get events => _events.stream;

  @override
  ProfileUiState build() {
    ref.onDispose(_events.dispose);
    final sessionUser = ref.read(sessionControllerProvider).user;
    final themeMode = ref.read(themeModeProvider);

    ref.listen<ThemeMode>(themeModeProvider, (_, next) {
      if (state.settings.themeMode != next) {
        state = state.copyWith(
          settings: state.settings.copyWith(themeMode: next),
        );
      }
    });

    ref.listen(sessionControllerProvider, (_, next) {
      if (next.user != state.user) {
        state = state.copyWith(
          user: next.user,
          clearUser: next.user == null,
        );
      }
    });

    return ProfileUiState(
      user: sessionUser,
      settings: ProfileSettings(themeMode: themeMode),
    );
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    await refresh();
  }

  Future<void> refresh() async {
    final session = ref.read(sessionControllerProvider);
    final genAtStart = session.sessionGeneration;
    final repo = ref.read(profileRepositoryProvider);

    state = state.copyWith(
      isLoading: state.user == null,
      clearErrorMessage: true,
    );

    ProfileSettings loadedSettings = state.settings;
    try {
      loadedSettings = await repo.loadSettings();
    } catch (_) {
      // Keep current settings if local storage is unavailable.
    }

    final results = await Future.wait<Object>(<Future<Object>>[
      repo.getCurrentUser(),
      repo.getStats(),
    ]);

    if (ref.read(sessionControllerProvider).sessionGeneration != genAtStart) {
      return;
    }

    final userResult = results[0] as Result<AuthUser>;
    final statsResult = results[1] as Result<ProfileStats>;

    SessionUser? nextUser = state.user ?? session.user;
    String? nextError;

    switch (userResult) {
      case Success<AuthUser>(:final data):
        nextUser = data;
      case Failure<AuthUser>(:final error):
        if (nextUser == null) {
          nextError = error.message;
        }
    }

    ProfileStats? nextStats = state.stats;
    if (statsResult case Success<ProfileStats>(:final data)) {
      nextStats = data;
    }

    final syncedSettings = loadedSettings.copyWith(
      themeMode: ref.read(themeModeProvider),
    );

    state = state.copyWith(
      isLoading: false,
      user: nextUser,
      stats: nextStats,
      settings: syncedSettings,
      errorMessage: nextError,
      clearErrorMessage: nextError == null,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.settings.themeMode == mode) return;
    state = state.copyWith(
      settings: state.settings.copyWith(themeMode: mode),
    );
    await ref.read(themeModeProvider.notifier).setThemeMode(mode);
  }

  Future<void> setDailyGoalMinutes(int minutes) async {
    final clamped = minutes.clamp(10, 240);
    state = state.copyWith(
      settings: state.settings.copyWith(dailyGoalMinutes: clamped),
    );
    try {
      await ref.read(profileRepositoryProvider).saveDailyGoalMinutes(clamped);
      _events.emit(
        ShowProfileMessage(
          message: 'Đã cập nhật mục tiêu học tập: $clamped phút/ngày.',
        ),
      );
    } catch (_) {
      _events.emit(
        const ShowProfileMessage(
          message: 'Không thể lưu mục tiêu học tập.',
          isError: true,
        ),
      );
    }
  }

  Future<void> setReminderEnabled(bool enabled) async {
    state = state.copyWith(
      settings: state.settings.copyWith(reminderEnabled: enabled),
    );
    try {
      await ref.read(profileRepositoryProvider).saveReminderEnabled(enabled);
    } catch (_) {
      _events.emit(
        const ShowProfileMessage(
          message: 'Không thể cập nhật cài đặt nhắc nhở.',
          isError: true,
        ),
      );
    }
  }

  Future<void> setReminderTime(String hhmm) async {
    state = state.copyWith(
      settings: state.settings.copyWith(reminderTime: hhmm),
    );
    try {
      await ref.read(profileRepositoryProvider).saveReminderTime(hhmm);
      _events.emit(
        ShowProfileMessage(message: 'Đã đặt giờ nhắc học lúc $hhmm.'),
      );
    } catch (_) {
      _events.emit(
        const ShowProfileMessage(
          message: 'Không thể lưu giờ nhắc học.',
          isError: true,
        ),
      );
    }
  }

  Future<void> setLanguageCode(String code) async {
    final normalized = code == 'en' ? 'en' : 'vi';
    state = state.copyWith(
      settings: state.settings.copyWith(languageCode: normalized),
    );
    try {
      await ref.read(profileRepositoryProvider).saveLanguageCode(normalized);
      _events.emit(
        ShowProfileMessage(
          message: normalized == 'en'
              ? 'Language preference saved (English).'
              : 'Đã lưu ngôn ngữ hiển thị (Tiếng Việt).',
        ),
      );
    } catch (_) {
      _events.emit(
        const ShowProfileMessage(
          message: 'Không thể lưu tùy chọn ngôn ngữ.',
          isError: true,
        ),
      );
    }
  }

  Future<void> logout() async {
    if (state.isLoggingOut) return;
    state = state.copyWith(isLoggingOut: true);

    try {
      await ref.read(googleSignInServiceProvider).signOut();
    } catch (_) {
      // Best-effort Google sign-out so local logout always finishes.
    }

    await ref.read(sessionControllerProvider.notifier).logout();
  }
}

final profileViewModelProvider =
    AutoDisposeNotifierProvider<ProfileViewModel, ProfileUiState>(
  ProfileViewModel.new,
);
