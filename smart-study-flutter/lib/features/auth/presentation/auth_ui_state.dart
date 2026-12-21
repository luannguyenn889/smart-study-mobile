import 'package:flutter/foundation.dart';

/// Immutable UI state for the Login screen.
@immutable
class LoginUiState {
  const LoginUiState({
    this.email = '',
    this.password = '',
    this.emailError,
    this.passwordError,
    this.generalError,
    this.isSubmitting = false,
    this.isGoogleSubmitting = false,
    this.obscurePassword = true,
  });

  final String email;
  final String password;
  final String? emailError;
  final String? passwordError;
  final String? generalError;
  final bool isSubmitting;
  final bool isGoogleSubmitting;
  final bool obscurePassword;

  bool get isBusy => isSubmitting || isGoogleSubmitting;

  LoginUiState copyWith({
    String? email,
    String? password,
    String? emailError,
    bool clearEmailError = false,
    String? passwordError,
    bool clearPasswordError = false,
    String? generalError,
    bool clearGeneralError = false,
    bool? isSubmitting,
    bool? isGoogleSubmitting,
    bool? obscurePassword,
  }) {
    return LoginUiState(
      email: email ?? this.email,
      password: password ?? this.password,
      emailError: clearEmailError ? null : (emailError ?? this.emailError),
      passwordError:
          clearPasswordError ? null : (passwordError ?? this.passwordError),
      generalError:
          clearGeneralError ? null : (generalError ?? this.generalError),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isGoogleSubmitting: isGoogleSubmitting ?? this.isGoogleSubmitting,
      obscurePassword: obscurePassword ?? this.obscurePassword,
    );
  }
}

/// Immutable UI state for the Register screen.
@immutable
class RegisterUiState {
  const RegisterUiState({
    this.fullName = '',
    this.email = '',
    this.password = '',
    this.confirmPassword = '',
    this.fullNameError,
    this.emailError,
    this.passwordError,
    this.confirmPasswordError,
    this.generalError,
    this.isSubmitting = false,
    this.isGoogleSubmitting = false,
    this.obscurePassword = true,
    this.obscureConfirmPassword = true,
  });

  final String fullName;
  final String email;
  final String password;
  final String confirmPassword;
  final String? fullNameError;
  final String? emailError;
  final String? passwordError;
  final String? confirmPasswordError;
  final String? generalError;
  final bool isSubmitting;
  final bool isGoogleSubmitting;
  final bool obscurePassword;
  final bool obscureConfirmPassword;

  bool get isBusy => isSubmitting || isGoogleSubmitting;

  RegisterUiState copyWith({
    String? fullName,
    String? email,
    String? password,
    String? confirmPassword,
    String? fullNameError,
    bool clearFullNameError = false,
    String? emailError,
    bool clearEmailError = false,
    String? passwordError,
    bool clearPasswordError = false,
    String? confirmPasswordError,
    bool clearConfirmPasswordError = false,
    String? generalError,
    bool clearGeneralError = false,
    bool? isSubmitting,
    bool? isGoogleSubmitting,
    bool? obscurePassword,
    bool? obscureConfirmPassword,
  }) {
    return RegisterUiState(
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      password: password ?? this.password,
      confirmPassword: confirmPassword ?? this.confirmPassword,
      fullNameError:
          clearFullNameError ? null : (fullNameError ?? this.fullNameError),
      emailError: clearEmailError ? null : (emailError ?? this.emailError),
      passwordError:
          clearPasswordError ? null : (passwordError ?? this.passwordError),
      confirmPasswordError: clearConfirmPasswordError
          ? null
          : (confirmPasswordError ?? this.confirmPasswordError),
      generalError:
          clearGeneralError ? null : (generalError ?? this.generalError),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isGoogleSubmitting: isGoogleSubmitting ?? this.isGoogleSubmitting,
      obscurePassword: obscurePassword ?? this.obscurePassword,
      obscureConfirmPassword:
          obscureConfirmPassword ?? this.obscureConfirmPassword,
    );
  }
}
