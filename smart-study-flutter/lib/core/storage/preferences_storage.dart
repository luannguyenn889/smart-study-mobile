import 'package:shared_preferences/shared_preferences.dart';

/// Stores non-sensitive UI preferences separately from auth tokens.
abstract interface class PreferencesStorage {
  Future<String?> getThemeMode();
  Future<void> setThemeMode(String mode);
  Future<bool> hasSeenOnboarding();
  Future<void> setHasSeenOnboarding(bool seen);
  Future<int> getDailyGoalMinutes();
  Future<void> setDailyGoalMinutes(int minutes);
  Future<bool> getReminderEnabled();
  Future<void> setReminderEnabled(bool enabled);
  Future<String> getReminderTime();
  Future<void> setReminderTime(String hhmm);
  Future<String> getLanguageCode();
  Future<void> setLanguageCode(String code);
}

class SharedPreferencesStorage implements PreferencesStorage {
  SharedPreferencesStorage({this._prefs});

  static const String _themeModeKey = 'smart_study_theme_mode';
  static const String _hasSeenOnboardingKey = 'smart_study_has_seen_onboarding';
  static const String _dailyGoalMinutesKey = 'smart_study_daily_goal_minutes';
  static const String _reminderEnabledKey = 'smart_study_reminder_enabled';
  static const String _reminderTimeKey = 'smart_study_reminder_time';
  static const String _languageCodeKey = 'smart_study_language_code';

  static const int defaultDailyGoalMinutes = 30;
  static const String defaultReminderTime = '20:00';
  static const String defaultLanguageCode = 'vi';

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

  @override
  Future<int> getDailyGoalMinutes() async {
    final prefs = await _instance();
    return prefs.getInt(_dailyGoalMinutesKey) ?? defaultDailyGoalMinutes;
  }

  @override
  Future<void> setDailyGoalMinutes(int minutes) async {
    final prefs = await _instance();
    await prefs.setInt(_dailyGoalMinutesKey, minutes);
  }

  @override
  Future<bool> getReminderEnabled() async {
    final prefs = await _instance();
    return prefs.getBool(_reminderEnabledKey) ?? false;
  }

  @override
  Future<void> setReminderEnabled(bool enabled) async {
    final prefs = await _instance();
    await prefs.setBool(_reminderEnabledKey, enabled);
  }

  @override
  Future<String> getReminderTime() async {
    final prefs = await _instance();
    return prefs.getString(_reminderTimeKey) ?? defaultReminderTime;
  }

  @override
  Future<void> setReminderTime(String hhmm) async {
    final prefs = await _instance();
    await prefs.setString(_reminderTimeKey, hhmm);
  }

  @override
  Future<String> getLanguageCode() async {
    final prefs = await _instance();
    return prefs.getString(_languageCodeKey) ?? defaultLanguageCode;
  }

  @override
  Future<void> setLanguageCode(String code) async {
    final prefs = await _instance();
    await prefs.setString(_languageCodeKey, code);
  }
}
