import 'package:flutter/foundation.dart';

import '../../../core/common/session_state.dart';
import '../data/profile_models.dart';

@immutable
class ProfileUiState {
  const ProfileUiState({
    this.isLoading = false,
    this.isLoggingOut = false,
    this.errorMessage,
    this.user,
    this.stats,
    this.settings = const ProfileSettings(),
  });

  final bool isLoading;
  final bool isLoggingOut;
  final String? errorMessage;
  final SessionUser? user;
  final ProfileStats? stats;
  final ProfileSettings settings;

  String get displayName {
    final name = user?.fullName.trim();
    if (name != null && name.isNotEmpty) return name;
    return 'Sinh viên';
  }

  String get displayEmail {
    final email = user?.email.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'Chưa xác định tài khoản';
  }

  String get initials {
    final parts = displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return 'SV';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  ProfileUiState copyWith({
    bool? isLoading,
    bool? isLoggingOut,
    String? errorMessage,
    bool clearErrorMessage = false,
    SessionUser? user,
    bool clearUser = false,
    ProfileStats? stats,
    bool clearStats = false,
    ProfileSettings? settings,
  }) {
    return ProfileUiState(
      isLoading: isLoading ?? this.isLoading,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      user: clearUser ? null : (user ?? this.user),
      stats: clearStats ? null : (stats ?? this.stats),
      settings: settings ?? this.settings,
    );
  }
}
