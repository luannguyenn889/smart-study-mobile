import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage_providers.dart';

ThemeMode parseThemeMode(String? raw) {
  return switch (raw?.trim().toLowerCase()) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

String serializeThemeMode(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

/// Manages app-wide [ThemeMode] with persistence in [PreferencesStorage].
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  Future<void> loadSavedThemeMode() async {
    try {
      final raw = await ref.read(preferencesStorageProvider).getThemeMode();
      state = parseThemeMode(raw);
    } catch (_) {
      state = ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      await ref
          .read(preferencesStorageProvider)
          .setThemeMode(serializeThemeMode(mode));
    } catch (_) {
      // Keep the in-memory theme updated even if local storage fails.
    }
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
