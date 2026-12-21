/// One-shot events emitted by Auth ViewModels.
sealed class AuthEvent {
  const AuthEvent();
}

final class NavigateToLogin extends AuthEvent {
  const NavigateToLogin({this.prefilledEmail});
  final String? prefilledEmail;
}

final class NavigateToRegister extends AuthEvent {
  const NavigateToRegister();
}

final class NavigateAfterLogin extends AuthEvent {
  const NavigateAfterLogin();
}

final class ShowAuthMessage extends AuthEvent {
  const ShowAuthMessage({
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;
}
