/// Sự kiện điều hướng một lần (one-shot events) phát ra từ `DashboardViewModel`.
/// Không lưu trong state bền vững để tránh điều hướng lặp khi widget rebuild.
sealed class DashboardEvent {
  const DashboardEvent();
}

final class OpenTutorEvent extends DashboardEvent {
  const OpenTutorEvent();
}

final class OpenQuizEvent extends DashboardEvent {
  const OpenQuizEvent();
}

final class OpenLibraryEvent extends DashboardEvent {
  const OpenLibraryEvent();
}

final class OpenFlashcardsEvent extends DashboardEvent {
  const OpenFlashcardsEvent();
}

final class OpenProgressEvent extends DashboardEvent {
  const OpenProgressEvent();
}

final class OpenCourseDetailEvent extends DashboardEvent {
  const OpenCourseDetailEvent(this.courseId);

  final String courseId;
}
