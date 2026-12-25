import 'package:dio/dio.dart';

import '../../../core/common/app_error.dart';
import 'chat_session_cache.dart';
import 'models/chat_models.dart';
import 'tutor_api.dart';
import 'tutor_repository.dart';

/// Triển khai thật của [TutorRepository] kết nối FastAPI + cache phiên chat.
class TutorRepositoryImpl implements TutorRepository {
  const TutorRepositoryImpl({
    required TutorApi api,
    required ChatSessionCache cache,
    required String? Function() getCurrentUserId,
  }) : _api = api,
       _cache = cache,
       _getCurrentUserId = getCurrentUserId;

  final TutorApi _api;
  final ChatSessionCache _cache;
  final String? Function() _getCurrentUserId;

  Future<List<ChatSessionModel>> readCachedSessions(
    String userId, {
    String? courseId,
  }) {
    return _cache.readSessions(userId, courseId: courseId);
  }

  TutorRepositoryException _mapDioError(DioException error) {
    final appError = AppError.fromDioException(error);
    return TutorRepositoryException(
      statusCode: appError.statusCode,
      message: appError.message,
    );
  }

  @override
  Future<ChatResponse> ask(ChatRequest request) async {
    try {
      final response = await _api.ask(request);
      final userId = _getCurrentUserId();
      if (userId != null && userId.isNotEmpty) {
        final now = DateTime.now().toUtc();
        final trimmed = request.question.trim();
        await _cache.upsertSession(
          userId,
          ChatSessionModel(
            id: response.sessionId,
            courseId: request.courseId,
            title: trimmed.length > 80 ? trimmed.substring(0, 80) : trimmed,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      return response;
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<List<ChatSessionModel>> getSessions({String? courseId}) async {
    try {
      final sessions = await _api.getSessions(courseId: courseId);
      final userId = _getCurrentUserId();
      if (userId != null && userId.isNotEmpty && courseId == null) {
        await _cache.saveSessions(userId, sessions);
      }
      return sessions;
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<List<ChatMessageModel>> getSessionMessages(String sessionId) async {
    try {
      return await _api.getSessionMessages(sessionId);
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<ChatMessageModel> submitFeedback({
    required String messageId,
    required ChatFeedbackType feedback,
  }) async {
    try {
      return await _api.submitFeedback(
        messageId: messageId,
        feedback: feedback,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<ChatSessionModel> renameSession({
    required String sessionId,
    required String title,
  }) async {
    try {
      final updated = await _api.renameSession(
        sessionId: sessionId,
        title: title,
      );
      final userId = _getCurrentUserId();
      if (userId != null && userId.isNotEmpty) {
        await _cache.upsertSession(userId, updated);
      }
      return updated;
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    try {
      await _api.deleteSession(sessionId);
      final userId = _getCurrentUserId();
      if (userId != null && userId.isNotEmpty) {
        await _cache.removeSession(userId, sessionId);
      }
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  @override
  Future<void> reindexDocument(
    String documentId, {
    String? embeddingProvider,
  }) async {
    try {
      await _api.reindexDocument(
        documentId,
        embeddingProvider: embeddingProvider,
      );
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }
}
