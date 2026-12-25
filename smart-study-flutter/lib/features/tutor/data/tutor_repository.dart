import 'models/chat_models.dart';

/// Lỗi chuẩn hóa tại tầng repository cho cụm AI Gia sư.
class TutorRepositoryException implements Exception {
  const TutorRepositoryException({required this.message, this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'TutorRepositoryException(statusCode: $statusCode, message: $message)';
}

/// Hợp đồng dữ liệu dùng chung cho AI Gia sư (RAG Tutor).
///
/// Sprint 1 dùng [FakeTutorRepository]. Sprint 2 sẽ bổ sung `TutorApi` nối
/// `Dio` client của TV1 mà không cần sửa giao diện/ViewModel.
abstract interface class TutorRepository {
  Future<ChatResponse> ask(ChatRequest request);

  Future<List<ChatSessionModel>> getSessions({String? courseId});

  Future<List<ChatMessageModel>> getSessionMessages(String sessionId);

  Future<ChatMessageModel> submitFeedback({
    required String messageId,
    required ChatFeedbackType feedback,
  });

  Future<ChatSessionModel> renameSession({
    required String sessionId,
    required String title,
  });

  Future<void> deleteSession(String sessionId);

  Future<void> reindexDocument(
    String documentId, {
    String? embeddingProvider,
  });
}
