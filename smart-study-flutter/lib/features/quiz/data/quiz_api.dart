import 'package:dio/dio.dart';

import 'quiz_models.dart';

class QuizApi {
  const QuizApi(this._dio);

  final Dio _dio;

  static const Duration _generateReceiveTimeout = Duration(seconds: 90);

  Future<QuizModel> generateQuiz(QuizGenerateRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/quizzes/generate',
      data: request.toJson(),
      options: Options(receiveTimeout: _generateReceiveTimeout),
    );
    return QuizModel.fromJson(response.data!);
  }

  Future<List<QuizModel>> listQuizzes({String? courseId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/quizzes',
      queryParameters: courseId != null && courseId.isNotEmpty
          ? <String, dynamic>{'course_id': courseId}
          : null,
    );
    final rawList = response.data ?? const <dynamic>[];
    return rawList
        .map((item) => QuizModel.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<QuizModel> getQuiz(String quizId) async {
    final response = await _dio.get<Map<String, dynamic>>('/quizzes/$quizId');
    return QuizModel.fromJson(response.data!);
  }

  Future<QuizSubmitResultModel> submitQuiz(
    String quizId,
    List<QuizSubmitAnswer> answers,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/quizzes/$quizId/submit',
      data: <String, dynamic>{
        'answers': answers.map((a) => a.toJson()).toList(growable: false),
      },
    );
    return QuizSubmitResultModel.fromJson(response.data!);
  }

  Future<void> deleteQuiz(String quizId) async {
    await _dio.delete<void>('/quizzes/$quizId');
  }

  Future<void> reindexDocument(String documentId) async {
    await _dio.post<void>('/documents/$documentId/reindex');
  }
}
