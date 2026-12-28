/// Sự kiện điều hướng một lần (one-shot events) phát ra từ `ProgressViewModel`.
sealed class ProgressEvent {
  const ProgressEvent();
}

/// Mở tab Luyện tập (Quiz) điền sẵn môn học và chủ đề yếu cần ôn.
final class PracticeWeakTopicQuizEvent extends ProgressEvent {
  const PracticeWeakTopicQuizEvent({
    required this.topic,
    this.courseId,
  });

  final String topic;
  final String? courseId;
}

/// Mở AI Gia sư kèm câu hỏi ôn tập chủ đề yếu.
final class PracticeWeakTopicTutorEvent extends ProgressEvent {
  const PracticeWeakTopicTutorEvent({
    required this.topic,
    this.courseId,
  });

  final String topic;
  final String? courseId;
}
