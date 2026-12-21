import 'package:flutter/foundation.dart';

enum SessionStatus {
  unknown,
  unauthenticated,
  authenticated,
}

/// Immutable representation of the currently authenticated user matching
/// backend `UserResponse` (`GET /api/v1/auth/me`, `POST /api/v1/auth/register`).
@immutable
class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String fullName;
  final DateTime createdAt;

  factory SessionUser.fromJson(Map<String, dynamic> json) {
    return SessionUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SessionUser &&
            other.id == id &&
            other.email == email &&
            other.fullName == fullName &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(id, email, fullName, createdAt);
}

/// Immutable global session state observed by routers and feature controllers.
@immutable
class SessionState {
  const SessionState({
    required this.status,
    this.user,
    this.sessionGeneration = 0,
    this.terminationMessage,
  });

  const SessionState.initial()
      : status = SessionStatus.unknown,
        user = null,
        sessionGeneration = 0,
        terminationMessage = null;

  final SessionStatus status;
  final SessionUser? user;

  /// Monotonically incremented whenever a session starts or ends so in-flight
  /// requests, polling, or refresh calls from an old session can be dropped.
  final int sessionGeneration;

  /// Optional one-time notice shown on Login when a session expires.
  final String? terminationMessage;

  bool get isAuthenticated => status == SessionStatus.authenticated && user != null;

  SessionState copyWith({
    SessionStatus? status,
    SessionUser? user,
    bool clearUser = false,
    int? sessionGeneration,
    String? terminationMessage,
    bool clearTerminationMessage = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      sessionGeneration: sessionGeneration ?? this.sessionGeneration,
      terminationMessage: clearTerminationMessage
          ? null
          : (terminationMessage ?? this.terminationMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SessionState &&
            other.status == status &&
            other.user == user &&
            other.sessionGeneration == sessionGeneration &&
            other.terminationMessage == terminationMessage);
  }

  @override
  int get hashCode =>
      Object.hash(status, user, sessionGeneration, terminationMessage);
}
