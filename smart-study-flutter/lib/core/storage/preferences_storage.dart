import 'package:shared_preferences/shared_preferences.dart';

/// Stores non-sensitive UI preferences separately from auth tokens.
abstract interface class PreferencesStorage {
  Future<String?> getThemeMode();
  Future<void> setThemeMode(String mode);
  Future<bool> hasSeenOnboarding();
  Future<void> setHasSeenOnboarding(bool seen);
}

class SharedPreferencesStorage implements PreferencesStorage {
  SharedPreferencesStorage({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _themeModeKey = 'smart_study_theme_mode';
  static const String _hasSeenOnboardingKey = 'smart_study_has_seen_onboarding';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<String?> getThemeMode() async {
    final prefs = await _instance();
    return prefs.getString(_themeModeKey);
  }

  @override
  Future<void> setThemeMode(String mode) async {
    final prefs = await _instance();
    await prefs.setString(_themeModeKey, mode);
  }

  @override
  Future<bool> hasSeenOnboarding() async {
    final prefs = await _instance();
    return prefs.getBool(_hasSeenOnboardingKey) ?? false;
  }

  @override
  Future<void> setHasSeenOnboarding(bool seen) async {
    final prefs = await _instance();
    await prefs.setBool(_hasSeenOnboardingKey, seen);
  }
}
