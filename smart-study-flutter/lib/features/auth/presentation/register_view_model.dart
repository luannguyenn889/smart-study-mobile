import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/one_shot_event.dart';
import '../../../core/common/result.dart';
import '../../../core/common/session_controller.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import '../data/google_sign_in_service.dart';
import 'auth_event.dart';
import 'auth_ui_state.dart';
import 'auth_validators.dart';

class RegisterViewModel extends AutoDisposeNotifier<RegisterUiState> {
  final EventController<AuthEvent> _events = EventController<AuthEvent>();

  Stream<AuthEvent> get events => _events.stream;

  @override
  RegisterUiState build() {
    ref.onDispose(_events.dispose);
    return const RegisterUiState();
  }

  void setFullName(String value) {
    state = state.copyWith(
      fullName: value,
      clearFullNameError: true,
      clearGeneralError: true,
    );
  }

  void setEmail(String value) {
    state = state.copyWith(
      email: value,
      clearEmailError: true,
      clearGeneralError: true,
    );
  }

  void setPassword(String value) {
    state = state.copyWith(
      password: value,
      clearPasswordError: true,
      clearGeneralError: true,
    );
  }

  void setConfirmPassword(String value) {
    state = state.copyWith(
      confirmPassword: value,
      clearConfirmPasswordError: true,
      clearGeneralError: true,
    );
  }

  void togglePasswordVisibility() {
    state = state.copyWith(obscurePassword: !state.obscurePassword);
  }

  void toggleConfirmPasswordVisibility() {
    state = state.copyWith(
      obscureConfirmPassword: !state.obscureConfirmPassword,
    );
  }

  Future<void> submit() async {
    if (state.isBusy) return;

    final fullNameError = AuthValidators.validateFullName(state.fullName);
    final emailError = AuthValidators.validateEmail(state.email);
    final passwordError = AuthValidators.validatePassword(state.password);
    final confirmPasswordError = AuthValidators.validateConfirmPassword(
      state.password,
      state.confirmPassword,
    );

    if (fullNameError != null ||
        emailError != null ||
        passwordError != null ||
        confirmPasswordError != null) {
      state = state.copyWith(
        fullNameError: fullNameError,
        emailError: emailError,
        passwordError: passwordError,
        confirmPasswordError: confirmPasswordError,
        clearGeneralError: true,
      );
      return;
    }

    state = state.copyWith(
      isSubmitting: true,
      clearFullNameError: true,
      clearEmailError: true,
      clearPasswordError: true,
      clearConfirmPasswordError: true,
      clearGeneralError: true,
    );

    final trimmedEmail = state.email.trim();
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.register(
      fullName: state.fullName.trim(),
      email: trimmedEmail,
      password: state.password,
    );

    switch (result) {
      case Success<AuthUser>():
        state = state.copyWith(isSubmitting: false);
        _events.emit(
          const ShowAuthMessage(
            message: 'Đăng ký thành công! Vui lòng đăng nhập.',
          ),
        );
        _events.emit(NavigateToLogin(prefilledEmail: trimmedEmail));
      case Failure<AuthUser>(:final error):
        state = state.copyWith(
          isSubmitting: false,
          generalError: error.message,
        );
        _events.emit(ShowAuthMessage(message: error.message, isError: true));
    }
  }

  Future<void> submitGoogleSignIn() async {
    if (state.isBusy) return;

    state = state.copyWith(isGoogleSubmitting: true, clearGeneralError: true);

    final googleService = ref.read(googleSignInServiceProvider);
    final googleResult = await googleService.signIn();

    switch (googleResult) {
      case GoogleSignInCancelled():
        state = state.copyWith(isGoogleSubmitting: false);
        return;
      case GoogleSignInFailure(:final message):
        state = state.copyWith(
          isGoogleSubmitting: false,
          generalError: message,
        );
        _events.emit(ShowAuthMessage(message: message, isError: true));
        return;
      case GoogleSignInSuccess(:final idToken):
        final repo = ref.read(authRepositoryProvider);
        final result = await repo.loginWithGoogle(idToken: idToken);
        switch (result) {
          case Success<AuthUser>(:final data):
            await ref
                .read(sessionControllerProvider.notifier)
                .onAuthenticated(data);
            state = state.copyWith(isGoogleSubmitting: false);
            _events.emit(const NavigateAfterLogin());
          case Failure<AuthUser>(:final error):
            state = state.copyWith(
              isGoogleSubmitting: false,
              generalError: error.message,
            );
            _events.emit(
              ShowAuthMessage(message: error.message, isError: true),
            );
        }
    }
  }

  void onLoginPressed() {
    _events.emit(const NavigateToLogin());
  }
}

final registerViewModelProvider =
    AutoDisposeNotifierProvider<RegisterViewModel, RegisterUiState>(
      RegisterViewModel.new,
    );
