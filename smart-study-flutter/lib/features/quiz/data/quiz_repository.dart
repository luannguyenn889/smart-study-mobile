import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import 'quiz_api.dart';
import 'quiz_models.dart';

abstract interface class QuizRepository {
  Future<Result<QuizModel>> generateQuiz(QuizGenerateRequest request);
  Future<Result<List<QuizModel>>> listQuizzes({String? courseId});
  Future<Result<QuizModel>> getQuiz(String quizId);
  Future<Result<QuizSubmitResultModel>> submitQuiz({
    required String quizId,
    required List<QuizSubmitAnswer> answers,
  });
  Future<Result<void>> deleteQuiz(String quizId);
  Future<Result<void>> reindexDocument(String documentId);
}

class QuizRepositoryImpl implements QuizRepository {
  const QuizRepositoryImpl(this._api);

  final QuizApi _api;

  @override
  Future<Result<QuizModel>> generateQuiz(QuizGenerateRequest request) async {
    try {
      final quiz = await _api.generateQuiz(request);
      return Success<QuizModel>(quiz);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode == 400) {
        return const Failure<QuizModel>(
          ValidationError(
            message:
                'Môn học chưa có tài liệu đã phân tích (READY) để tạo bài trắc nghiệm.',
          ),
        );
      }
      if (statusCode == 503) {
        return const Failure<QuizModel>(
          ServiceUnavailableError(
            message:
                'Hệ thống AI tạm thời chưa thể tạo câu hỏi hợp lệ. Vui lòng thử lại.',
          ),
        );
      }
      return Failure<QuizModel>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<QuizModel>(
        UnknownError(
          message: 'Không thể tạo bài trắc nghiệm. Vui lòng thử lại.',
        ),
      );
    }
  }

  @override
  Future<Result<List<QuizModel>>> listQuizzes({String? courseId}) async {
    try {
      final quizzes = await _api.listQuizzes(courseId: courseId);
      return Success<List<QuizModel>>(quizzes);
    } on DioException catch (e) {
      return Failure<List<QuizModel>>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<List<QuizModel>>(
        UnknownError(message: 'Không thể tải danh sách bài trắc nghiệm.'),
      );
    }
  }

  @override
  Future<Result<QuizModel>> getQuiz(String quizId) async {
    try {
      final quiz = await _api.getQuiz(quizId);
      return Success<QuizModel>(quiz);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const Failure<QuizModel>(
          NotFoundError(message: 'Không tìm thấy bài trắc nghiệm.'),
        );
      }
      return Failure<QuizModel>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<QuizModel>(
        UnknownError(message: 'Không thể tải nội dung bài trắc nghiệm.'),
      );
    }
  }

  @override
  Future<Result<QuizSubmitResultModel>> submitQuiz({
    required String quizId,
    required List<QuizSubmitAnswer> answers,
  }) async {
    try {
      final result = await _api.submitQuiz(quizId, answers);
      return Success<QuizSubmitResultModel>(result);
    } on DioException catch (e) {
      return Failure<QuizSubmitResultModel>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<QuizSubmitResultModel>(
        UnknownError(message: 'Không thể nộp bài. Vui lòng thử lại.'),
      );
    }
  }

  @override
  Future<Result<void>> deleteQuiz(String quizId) async {
    try {
      await _api.deleteQuiz(quizId);
      return const Success<void>(null);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const Failure<void>(
          NotFoundError(message: 'Bài trắc nghiệm không tồn tại hoặc đã bị xóa.'),
        );
      }
      return Failure<void>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<void>(
        UnknownError(message: 'Không thể xóa bài trắc nghiệm. Vui lòng thử lại.'),
      );
    }
  }

  @override
  Future<Result<void>> reindexDocument(String documentId) async {
    try {
      await _api.reindexDocument(documentId);
      return const Success<void>(null);
    } on DioException catch (e) {
      return Failure<void>(AppError.fromDioException(e));
    } catch (_) {
      return const Failure<void>(
        UnknownError(message: 'Không thể phân tích lại tài liệu. Vui lòng thử lại.'),
      );
    }
  }
}

final quizApiProvider = Provider<QuizApi>(
  (ref) => QuizApi(ref.watch(dioProvider)),
);

final quizRepositoryProvider = Provider<QuizRepository>(
  (ref) => QuizRepositoryImpl(ref.watch(quizApiProvider)),
);
