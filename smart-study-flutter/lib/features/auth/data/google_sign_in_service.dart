import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/network/api_config.dart';

/// Initializes Firebase if local config is present; returns false otherwise.
Future<bool> initializeFirebaseSafely() async {
  if (Firebase.apps.isNotEmpty) {
    return true;
  }

  try {
    if (kIsWeb) {
      if (!ApiConfig.hasFirebaseWebConfig) {
        return false;
      }
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: ApiConfig.firebaseApiKey,
          appId: ApiConfig.firebaseAppId,
          messagingSenderId: ApiConfig.firebaseMessagingSenderId,
          projectId: ApiConfig.firebaseProjectId,
          authDomain: ApiConfig.firebaseAuthDomain.isEmpty
              ? null
              : ApiConfig.firebaseAuthDomain,
        ),
      );
      return true;
    }

    await Firebase.initializeApp();
    return true;
  } catch (_) {
    return false;
  }
}

/// Result of attempting Google Sign-In on the client device.
sealed class GoogleSignInResult {
  const GoogleSignInResult();
}

final class GoogleSignInSuccess extends GoogleSignInResult {
  const GoogleSignInSuccess(this.idToken);
  final String idToken;
}

final class GoogleSignInCancelled extends GoogleSignInResult {
  const GoogleSignInCancelled();
}

final class GoogleSignInFailure extends GoogleSignInResult {
  const GoogleSignInFailure(this.message);
  final String message;
}

/// Abstract wrapper around Firebase Auth Google Sign-In for testability.
abstract interface class GoogleSignInService {
  Future<GoogleSignInResult> signIn();
  Future<void> signOut();
}

class GoogleSignInServiceImpl implements GoogleSignInService {
  GoogleSignInServiceImpl({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn;

  final GoogleSignIn? _googleSignIn;

  GoogleSignIn _resolveGoogleSignIn({String? serverClientId}) {
    return _googleSignIn ??
        GoogleSignIn(
          scopes: const <String>['email', 'profile'],
          clientId: null,
          serverClientId: serverClientId ??
              ApiConfig.googleServerClientId ??
              ApiConfig.googleClientId,
        );
  }

  @override
  Future<GoogleSignInResult> signIn() async {
    final ready = await initializeFirebaseSafely();
    if (!ready) {
      final fallbackServerClientId =
          ApiConfig.googleServerClientId ?? ApiConfig.googleClientId;
      if (!kIsWeb && fallbackServerClientId != null) {
        return _signInDirectGoogle(fallbackServerClientId);
      }
      return const GoogleSignInFailure(
        'Chưa cấu hình Firebase. Vui lòng thêm google-services.json (Android) '
        'hoặc truyền --dart-define=GOOGLE_CLIENT_ID=... khi chạy app.',
      );
    }

    try {
      final provider = GoogleAuthProvider()
        ..addScope('email')
        ..addScope('profile')
        ..setCustomParameters(const <String, String>{
          'prompt': 'select_account',
        });

      UserCredential credential;
      if (kIsWeb) {
        credential = await FirebaseAuth.instance.signInWithPopup(provider);
      } else {
        credential = await _signInMobileWithFallback(provider);
      }

      final idToken = await credential.user?.getIdToken();
      if (idToken == null || idToken.trim().isEmpty) {
        return const GoogleSignInFailure(
          'Không lấy được mã xác thực Firebase. Vui lòng thử lại.',
        );
      }

      return GoogleSignInSuccess(idToken);
    } on _CancelledSignIn {
      return const GoogleSignInCancelled();
    } on FirebaseAuthException catch (e) {
      debugPrint('FirebaseAuthException: code=${e.code} message=${e.message}');
      final code = e.code.toLowerCase();
      if (code == 'popup-closed-by-user' ||
          code == 'cancelled-popup-request' ||
          code == 'web-context-canceled' ||
          code == 'canceled' ||
          code == 'cancelled') {
        return const GoogleSignInCancelled();
      }
      return const GoogleSignInFailure(
        'Đăng nhập Google thất bại. Vui lòng kiểm tra cấu hình Firebase và thử lại.',
      );
    } on PlatformException catch (e) {
      debugPrint(
        'GoogleSignIn PlatformException: code=${e.code} message=${e.message} details=${e.details}',
      );
      final code = e.code.toLowerCase();
      if (code.contains('canceled') || code.contains('cancelled')) {
        return const GoogleSignInCancelled();
      }
      return const GoogleSignInFailure(
        'Đăng nhập Google thất bại. Vui lòng kiểm tra SHA-1 / Firebase và thử lại.',
      );
    } catch (e) {
      debugPrint('GoogleSignIn error: $e');
      return const GoogleSignInFailure(
        'Không thể mở đăng nhập Google. Vui lòng thử lại.',
      );
    }
  }

  Future<GoogleSignInResult> _signInDirectGoogle(String serverClientId) async {
    try {
      final account =
          await _resolveGoogleSignIn(serverClientId: serverClientId).signIn();
      if (account == null) {
        return const GoogleSignInCancelled();
      }
      final googleAuth = await account.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.trim().isEmpty) {
        return const GoogleSignInFailure(
          'Không lấy được Google ID Token. Kiểm tra lại GOOGLE_CLIENT_ID và SHA-1.',
        );
      }
      return GoogleSignInSuccess(idToken);
    } on PlatformException catch (e) {
      debugPrint(
        'Direct GoogleSignIn PlatformException: code=${e.code} message=${e.message} details=${e.details}',
      );
      final code = e.code.toLowerCase();
      if (code.contains('canceled') || code.contains('cancelled')) {
        return const GoogleSignInCancelled();
      }
      return const GoogleSignInFailure(
        'Đăng nhập Google thất bại. Vui lòng kiểm tra SHA-1 / OAuth Client ID và thử lại.',
      );
    } catch (e) {
      debugPrint('Direct GoogleSignIn error: $e');
      return const GoogleSignInFailure(
        'Không thể mở đăng nhập Google. Vui lòng thử lại.',
      );
    }
  }

  Future<UserCredential> _signInMobileWithFallback(
    GoogleAuthProvider provider,
  ) async {
    try {
      final account = await _resolveGoogleSignIn().signIn();
      if (account == null) {
        throw const _CancelledSignIn();
      }
      final googleAuth = await account.authentication;
      final oauthCredential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      return await FirebaseAuth.instance.signInWithCredential(oauthCredential);
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final message = (e.message ?? '').toLowerCase();
      if (code.contains('canceled') || code.contains('cancelled')) {
        throw const _CancelledSignIn();
      }
      final shouldFallback = code.contains('sign_in_failed') ||
          message.contains('12500') ||
          message.contains('10:');
      if (!shouldFallback) rethrow;
      debugPrint(
        'Native GoogleSignIn failed (${e.code}: ${e.message}), falling back to Firebase provider.',
      );
      return FirebaseAuth.instance.signInWithProvider(provider);
    }
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    if (!kIsWeb) {
      try {
        await _resolveGoogleSignIn().signOut();
      } catch (_) {}
    }
  }
}

final class _CancelledSignIn implements Exception {
  const _CancelledSignIn();
}

final googleSignInServiceProvider = Provider<GoogleSignInService>(
  (ref) => GoogleSignInServiceImpl(),
);
