import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/storage/preferences_storage.dart';
import '../../../core/storage/storage_providers.dart';
import '../../../core/storage/theme_mode_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../auth/data/auth_repository.dart';
import 'profile_api.dart';
import 'profile_models.dart';

abstract interface class ProfileRepository {
  Future<Result<AuthUser>> getCurrentUser();
  Future<Result<ProfileStats>> getStats();
  Future<ProfileSettings> loadSettings();
  Future<void> saveDailyGoalMinutes(int minutes);
  Future<void> saveReminderEnabled(bool enabled);
  Future<void> saveReminderTime(String hhmm);
  Future<void> saveLanguageCode(String code);
}

class ProfileRepositoryImpl implements ProfileRepository {
  const ProfileRepositoryImpl({
    required this._authRepository,
    required this._api,
    required PreferencesStorage preferencesStorage,
  }) : _preferences = preferencesStorage;

  final AuthRepository _authRepository;
  final ProfileApi _api;
  final PreferencesStorage _preferences;

  @override
  Future<Result<AuthUser>> getCurrentUser() => _authRepository.getCurrentUser();

  @override
  Future<Result<ProfileStats>> getStats() async {
    try {
      final stats = await _api.getProgressSummary();
      return Success<ProfileStats>(stats);
    } on DioException catch (e) {
      return Failure<ProfileStats>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<ProfileStats>(
        UnknownError(message: 'Không thể tải thống kê học tập.'),
      );
    }
  }

  @override
  Future<ProfileSettings> loadSettings() async {
    final results = await Future.wait<Object?>(<Future<Object?>>[
      _preferences.getThemeMode(),
      _preferences.getDailyGoalMinutes(),
      _preferences.getReminderEnabled(),
      _preferences.getReminderTime(),
      _preferences.getLanguageCode(),
    ]);

    return ProfileSettings(
      themeMode: parseThemeMode(results[0] as String?),
      dailyGoalMinutes: results[1] as int,
      reminderEnabled: results[2] as bool,
      reminderTime: results[3] as String,
      languageCode: results[4] as String,
    );
  }

  @override
  Future<void> saveDailyGoalMinutes(int minutes) =>
      _preferences.setDailyGoalMinutes(minutes);

  @override
  Future<void> saveReminderEnabled(bool enabled) =>
      _preferences.setReminderEnabled(enabled);

  @override
  Future<void> saveReminderTime(String hhmm) =>
      _preferences.setReminderTime(hhmm);

  @override
  Future<void> saveLanguageCode(String code) =>
      _preferences.setLanguageCode(code);
}

final profileApiProvider = Provider<ProfileApi>(
  (ref) => ProfileApi(ref.watch(dioProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepositoryImpl(
    authRepository: ref.watch(authRepositoryProvider),
    api: ref.watch(profileApiProvider),
    preferencesStorage: ref.watch(preferencesStorageProvider),
  ),
);
