import 'package:dio/dio.dart';

import '../../../core/common/app_error.dart';
import 'flashcard_api.dart';
import 'flashcard_repository.dart';
import 'models/flashcard_models.dart';

/// Triển khai thật của [FlashcardRepository] kết nối FastAPI backend.
class FlashcardRepositoryImpl implements FlashcardRepository {
  const FlashcardRepositoryImpl({required this.api});

  final FlashcardApi api;

  FlashcardRepositoryException _mapDioError(
    DioException error, {
    bool isGenerate = false,
  }) {
    final statusCode = error.response?.statusCode;
    if (statusCode == 503) {
      return const FlashcardRepositoryException(
        statusCode: 503,
        message:
            'Hệ thống AI tạm thời bận hoặc chưa thể tạo thẻ ghi nhớ lúc này. '
            'Vui lòng thử lại sau ít phút.',
      );
    }
    if (statusCode == 400 && isGenerate) {
      return const FlashcardRepositoryException(
        statusCode: 400,
        message:
            'Môn học hoặc tài liệu đã chọn chưa có nội dung đã phân tích xong (READY).',
      );
    }
    if (statusCode == 404) {
      return const FlashcardRepositoryException(
        statusCode: 404,
        message: 'Không tìm thấy môn học hoặc thẻ ghi nhớ tương ứng.',
      );
    }
    final appError = AppError.fromDioException(error);
    return FlashcardRepositoryException(
      statusCode: appError.statusCode,
      message: appError.message,
    );
  }

  @override
  Future<List<FlashcardModel>> generateFlashcards(
    FlashcardGenerateRequest request,
  ) async {
    if (request.numCards < 1 || request.numCards > 20) {
      throw const FlashcardRepositoryException(
        statusCode: 400,
        message: 'Số lượng thẻ cần tạo phải nằm trong khoảng từ 1 đến 20.',
      );
    }
    try {
      final cards = await api.generateFlashcards(request);
      if (cards.isEmpty) {
        throw const FlashcardRepositoryException(
          statusCode: 503,
          message:
              'Không tạo được thẻ ghi nhớ hợp lệ từ tài liệu. Vui lòng thử lại.',
        );
      }
      return cards;
    } on FlashcardRepositoryException {
      rethrow;
    } on DioException catch (error) {
      throw _mapDioError(error, isGenerate: true);
    }
  }

  @override
  Future<List<FlashcardModel>> getDueFlashcards({String? courseId}) async {
    try {
      return await api.getDueFlashcards(courseId: courseId);
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<FlashcardModel> reviewFlashcard({
    required String flashcardId,
    required FlashcardRating rating,
  }) async {
    try {
      return await api.reviewFlashcard(
        flashcardId: flashcardId,
        rating: rating,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }
}
