import 'models/flashcard_models.dart';

/// Lỗi chuẩn hóa tại tầng repository cho cụm Flashcards.
class FlashcardRepositoryException implements Exception {
  const FlashcardRepositoryException({required this.message, this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'FlashcardRepositoryException(statusCode: $statusCode, message: $message)';
}

/// Hợp đồng dữ liệu cho Flashcards & Spaced Repetition.
abstract interface class FlashcardRepository {
  Future<List<FlashcardModel>> generateFlashcards(
    FlashcardGenerateRequest request,
  );

  Future<List<FlashcardModel>> getDueFlashcards({String? courseId});

  Future<FlashcardModel> reviewFlashcard({
    required String flashcardId,
    required FlashcardRating rating,
  });
}
