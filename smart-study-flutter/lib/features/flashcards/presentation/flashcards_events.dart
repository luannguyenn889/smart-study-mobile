import '../data/models/flashcard_models.dart';

/// Sự kiện một lần (one-shot events) cho `FlashcardHubViewModel`.
sealed class FlashcardHubEvent {
  const FlashcardHubEvent();
}

final class NavigateToFlashcardReview extends FlashcardHubEvent {
  const NavigateToFlashcardReview({
    required this.cards,
    this.courseId,
    this.courseTitle,
    this.documentNameById = const <String, String>{},
  });

  final List<FlashcardModel> cards;
  final String? courseId;
  final String? courseTitle;
  final Map<String, String> documentNameById;
}

final class ShowFlashcardHubMessage extends FlashcardHubEvent {
  const ShowFlashcardHubMessage(this.message, {this.isError = false});

  final String message;
  final bool isError;
}

/// Sự kiện một lần (one-shot events) cho `FlashcardsViewModel` (màn ôn tập).
sealed class FlashcardReviewEvent {
  const FlashcardReviewEvent();
}

final class NavigateToFlashcardSummary extends FlashcardReviewEvent {
  const NavigateToFlashcardSummary(this.summary);

  final FlashcardSessionSummary summary;
}

final class OpenFlashcardSourcePdf extends FlashcardReviewEvent {
  const OpenFlashcardSourcePdf({
    required this.documentId,
    required this.page,
    this.excerpt,
  });

  final String documentId;
  final int page;
  final String? excerpt;
}

final class ShowFlashcardReviewMessage extends FlashcardReviewEvent {
  const ShowFlashcardReviewMessage(this.message, {this.isError = false});

  final String message;
  final bool isError;
}
