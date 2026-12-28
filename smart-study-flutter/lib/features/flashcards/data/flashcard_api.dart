import 'package:dio/dio.dart';

import 'models/flashcard_models.dart';

/// Client gọi REST API thực cho Flashcards & Spaced Repetition (TV4).
class FlashcardApi {
  const FlashcardApi(this._dio);

  final Dio _dio;

  static const Duration _generateReceiveTimeout = Duration(seconds: 90);

  Future<List<FlashcardModel>> generateFlashcards(
    FlashcardGenerateRequest request,
  ) async {
    final response = await _dio.post<List<dynamic>>(
      '/flashcards/generate',
      data: request.toJson(),
      options: Options(receiveTimeout: _generateReceiveTimeout),
    );
    final raw = response.data ?? const <dynamic>[];
    return raw
        .map((item) => FlashcardModel.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<FlashcardModel>> getDueFlashcards({String? courseId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/flashcards/review',
      queryParameters: courseId != null && courseId.isNotEmpty
          ? <String, dynamic>{'course_id': courseId}
          : null,
    );
    final raw = response.data ?? const <dynamic>[];
    return raw
        .map((item) => FlashcardModel.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<FlashcardModel> reviewFlashcard({
    required String flashcardId,
    required FlashcardRating rating,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/flashcards/$flashcardId/review',
      data: FlashcardReviewRequest(rating: rating).toJson(),
    );
    return FlashcardModel.fromJson(response.data ?? const <String, dynamic>{});
  }
}
