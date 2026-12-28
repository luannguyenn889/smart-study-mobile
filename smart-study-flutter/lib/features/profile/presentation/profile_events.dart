sealed class ProfileEvent {
  const ProfileEvent();
}

final class ShowProfileMessage extends ProfileEvent {
  const ShowProfileMessage({
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;
}
