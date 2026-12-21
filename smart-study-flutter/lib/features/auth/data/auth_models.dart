import 'package:flutter/foundation.dart';

export '../../../core/common/session_state.dart' show SessionUser;
export '../../../core/storage/token_storage.dart' show TokenPair;

import '../../../core/common/session_state.dart';

/// Feature-scoped alias for the authenticated user model (`UserResponse`).
typedef AuthUser = SessionUser;

/// Payload for `POST /api/v1/auth/register`.
@immutable
class RegisterRequest {
  const RegisterRequest({
    required this.email,
    required this.fullName,
    required this.password,
  });

  final String email;
  final String fullName;
  final String password;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'email': email.trim(),
      'full_name': fullName.trim(),
      'password': password,
    };
  }
}

/// Payload for `POST /api/v1/auth/login`.
@immutable
class LoginRequest {
  const LoginRequest({
    required this.email,
    required this.password,
  });

  final String email;
  final String password;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'email': email.trim(),
      'password': password,
    };
  }
}
