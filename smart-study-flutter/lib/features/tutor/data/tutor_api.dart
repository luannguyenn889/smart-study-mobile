import 'package:dio/dio.dart';

import 'models/chat_models.dart';

/// Client gọi REST API thực cho AI Gia sư (RAG Tutor).
class TutorApi {
  const TutorApi(this._dio);

  final Dio _dio;

  static const Duration _ragReceiveTimeout = Duration(seconds: 60);

  Future<ChatResponse> ask(ChatRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat',
      data: request.toJson(),
      options: Options(receiveTimeout: _ragReceiveTimeout),
    );
    return ChatResponse.fromJson(response.data ?? const <String, dynamic>{});
  }

  Future<List<ChatSessionModel>> getSessions({String? courseId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/chat/sessions',
      queryParameters: courseId == null ? null : {'course_id': courseId},
    );
    final raw = response.data ?? const <dynamic>[];
    return raw
        .map((item) => ChatSessionModel.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<ChatMessageModel>> getSessionMessages(String sessionId) async {
    final response = await _dio.get<List<dynamic>>(
      '/chat/sessions/$sessionId/messages',
    );
    final raw = response.data ?? const <dynamic>[];
    return raw
        .map((item) => ChatMessageModel.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<ChatMessageModel> submitFeedback({
    required String messageId,
    required ChatFeedbackType feedback,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/messages/$messageId/feedback',
      data: ChatFeedbackRequest(feedback: feedback).toJson(),
    );
    return ChatMessageModel.fromJson(response.data ?? const <String, dynamic>{});
  }

  Future<ChatSessionModel> renameSession({
    required String sessionId,
    required String title,
  }) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/chat/sessions/$sessionId',
      data: {'title': title},
    );
    return ChatSessionModel.fromJson(response.data ?? const <String, dynamic>{});
  }

  Future<void> deleteSession(String sessionId) async {
    await _dio.delete<void>('/chat/sessions/$sessionId');
  }

  Future<void> reindexDocument(
    String documentId, {
    String? embeddingProvider,
  }) async {
    await _dio.post<void>(
      '/documents/$documentId/reindex',
      queryParameters: embeddingProvider == null
          ? null
          : {'embedding_provider': embeddingProvider},
    );
  }
}
