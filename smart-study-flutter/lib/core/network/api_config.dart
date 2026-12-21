import 'package:flutter/foundation.dart';

/// Environment config read from `--dart-define`.
abstract final class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: '',
  );

  static const String _envGoogleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
    defaultValue: '',
  );

  static const String _envGoogleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const String _envFirebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: '',
  );

  static const String _envFirebaseAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '',
  );

  static const String _envFirebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '',
  );

  static const String _envFirebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: '',
  );

  static const String _envFirebaseAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
    defaultValue: '',
  );

  static const String _androidEmulatorDefault = 'http://10.0.2.2:8000/api/v1';
  static const String _localhostDefault = 'http://localhost:8000/api/v1';

  static String get firebaseApiKey => _envFirebaseApiKey.trim();
  static String get firebaseAppId => _envFirebaseAppId.trim();
  static String get firebaseMessagingSenderId =>
      _envFirebaseMessagingSenderId.trim();
  static String get firebaseProjectId => _envFirebaseProjectId.trim();
  static String get firebaseAuthDomain => _envFirebaseAuthDomain.trim();

  static bool get hasFirebaseWebConfig =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseMessagingSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  static String? get googleClientId {
    final trimmed = _envGoogleClientId.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? get googleServerClientId {
    final trimmed = _envGoogleServerClientId.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String get baseUrl {
    final raw = _envBaseUrl.trim().isNotEmpty
        ? _envBaseUrl.trim()
        : defaultBaseUrl;
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  static String get defaultBaseUrl {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _androidEmulatorDefault;
    }
    return _localhostDefault;
  }
}
