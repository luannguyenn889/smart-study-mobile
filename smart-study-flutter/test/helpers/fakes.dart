import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/common/user_data_cleaner.dart';
import 'package:smart_study_flutter/core/storage/preferences_storage.dart';
import 'package:smart_study_flutter/core/storage/token_storage.dart';
import 'package:smart_study_flutter/features/auth/data/auth_models.dart';
import 'package:smart_study_flutter/features/auth/data/auth_repository.dart';
import 'package:smart_study_flutter/features/auth/data/google_sign_in_service.dart';

class FakeTokenStorage implements TokenStorage {
  FakeTokenStorage([this._tokens]);

  TokenPair? _tokens;
  int clearCalls = 0;
  int saveCalls = 0;

  @override
  Future<void> clearTokens() async {
    clearCalls++;
    _tokens = null;
  }

  @override
  Future<String?> readAccessToken() async => _tokens?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _tokens?.refreshToken;

  @override
  Future<TokenPair?> readTokens() async => _tokens;

  @override
  Future<void> saveTokens(TokenPair tokens) async {
    saveCalls++;
    _tokens = tokens;
  }
}

class FakePreferencesStorage implements PreferencesStorage {
  String? themeMode;
  bool seenOnboarding = false;
  int dailyGoalMinutes = 30;
  bool reminderEnabled = false;
  String reminderTime = '20:00';
  String languageCode = 'vi';

  @override
  Future<String?> getThemeMode() async => themeMode;

  @override
  Future<bool> hasSeenOnboarding() async => seenOnboarding;

  @override
  Future<void> setHasSeenOnboarding(bool seen) async {
    seenOnboarding = seen;
  }

  @override
  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
  }

  @override
  Future<int> getDailyGoalMinutes() async => dailyGoalMinutes;

  @override
  Future<void> setDailyGoalMinutes(int minutes) async {
    dailyGoalMinutes = minutes;
  }

  @override
  Future<bool> getReminderEnabled() async => reminderEnabled;

  @override
  Future<void> setReminderEnabled(bool enabled) async {
    reminderEnabled = enabled;
  }

  @override
  Future<String> getReminderTime() async => reminderTime;

  @override
  Future<void> setReminderTime(String hhmm) async {
    reminderTime = hhmm;
  }

  @override
  Future<String> getLanguageCode() async => languageCode;

  @override
  Future<void> setLanguageCode(String code) async {
    languageCode = code;
  }
}

class FakeUserDataCleaner implements UserDataCleaner {
  final List<String> clearedUserIds = <String>[];
  int clearAllPdfCachesCalls = 0;
  int clearAllCacheCalls = 0;
  Future<void> Function(String userId)? onClearUserData;

  @override
  Future<void> clearUserCache(String userId) => clearUserData(userId);

  @override
  Future<void> clearAllCache() async {
    clearAllCacheCalls++;
  }

  @override
  Future<void> clearUserData(String userId) async {
    clearedUserIds.add(userId);
    await onClearUserData?.call(userId);
  }

  @override
  Future<void> clearAllPdfCaches() async {
    clearAllPdfCachesCalls++;
  }
}

class FakeGoogleSignInService implements GoogleSignInService {
  GoogleSignInResult signInResult = const GoogleSignInCancelled();
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<GoogleSignInResult> signIn() async {
    signInCalls++;
    return signInResult;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}

class FakeAuthRepository implements AuthRepository {
  Result<AuthUser>? registerResult;
  Result<AuthUser>? loginResult;
  Result<AuthUser>? googleLoginResult;
  Result<AuthUser>? getCurrentUserResult;

  Future<Result<AuthUser>> Function()? onGetCurrentUser;
  int registerCalls = 0;
  int loginCalls = 0;
  int googleLoginCalls = 0;
  int getCurrentUserCalls = 0;

  @override
  Future<Result<AuthUser>> getCurrentUser() async {
    getCurrentUserCalls++;
    if (onGetCurrentUser != null) {
      return onGetCurrentUser!();
    }
    return getCurrentUserResult!;
  }

  @override
  Future<Result<AuthUser>> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    return loginResult!;
  }

  @override
  Future<Result<AuthUser>> loginWithGoogle({required String idToken}) async {
    googleLoginCalls++;
    return googleLoginResult!;
  }

  @override
  Future<Result<AuthUser>> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    return registerResult!;
  }
}

class FakeHttpClientAdapter implements HttpClientAdapter {
  FakeHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

SessionUser makeTestUser({
  String id = 'user-1',
  String email = 'sv@example.com',
  String fullName = 'Nguyễn Văn A',
}) {
  return SessionUser(
    id: id,
    email: email,
    fullName: fullName,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}
