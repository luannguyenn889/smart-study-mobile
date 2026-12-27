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

class LoginViewModel extends AutoDisposeNotifier<LoginUiState> {
  final EventController<AuthEvent> _events = EventController<AuthEvent>();

  Stream<AuthEvent> get events => _events.stream;

  @override
  LoginUiState build() {
    ref.onDispose(_events.dispose);
    return const LoginUiState();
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

  void togglePasswordVisibility() {
    state = state.copyWith(obscurePassword: !state.obscurePassword);
  }

  Future<void> submit() async {
    if (state.isBusy) return;

    final emailError = AuthValidators.validateEmail(state.email);
    final passwordError = AuthValidators.validatePassword(state.password);

    if (emailError != null || passwordError != null) {
      state = state.copyWith(
        emailError: emailError,
        passwordError: passwordError,
        clearGeneralError: true,
      );
      return;
    }

    state = state.copyWith(
      isSubmitting: true,
      clearEmailError: true,
      clearPasswordError: true,
      clearGeneralError: true,
    );

    final repo = ref.read(authRepositoryProvider);
    final result = await repo.login(
      email: state.email.trim(),
      password: state.password,
    );

    switch (result) {
      case Success<AuthUser>(:final data):
        await ref
            .read(sessionControllerProvider.notifier)
            .onAuthenticated(data);
        state = state.copyWith(isSubmitting: false);
        _events.emit(const NavigateAfterLogin());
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

  void onRegisterPressed() {
    _events.emit(const NavigateToRegister());
  }
}

final loginViewModelProvider =
    AutoDisposeNotifierProvider<LoginViewModel, LoginUiState>(
      LoginViewModel.new,
    );
