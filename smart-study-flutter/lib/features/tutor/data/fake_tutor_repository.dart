import 'models/chat_models.dart';
import 'models/citation_item.dart';
import 'tutor_repository.dart';

/// Triển khai giả lập của [TutorRepository] phục vụ Prototype & Test Sprint 1.
class FakeTutorRepository implements TutorRepository {
  FakeTutorRepository({
    this.simulateFallback = false,
    this.simulateError = false,
    this.delay = Duration.zero,
  }) : _sessions = _seedSessions(),
       _messagesBySession = _seedMessages();

  bool simulateFallback;
  bool simulateError;
  Duration delay;

  final List<ChatSessionModel> _sessions;
  final Map<String, List<ChatMessageModel>> _messagesBySession;
  final List<String> reindexedDocumentIds = <String>[];

  static const List<CitationItem> sampleCitations = [
    CitationItem(
      documentId: 'doc-java-oop-001',
      documentName: 'Giao_trinh_Java_OOP_PTIT.pdf',
      page: 42,
      chunkId: 'chunk-java-p42-01',
      excerpt:
          'Tính đa hình cho phép một biến tham chiếu kiểu lớp cha có thể trỏ tới '
          'đối tượng của lớp con, giúp mã nguồn linh hoạt và dễ mở rộng. '
          'Khi gọi phương thức bị ghi đè (override), JVM sẽ tự động xác định '
          'phiên bản phương thức của lớp con tại thời điểm chạy (Runtime) '
          'thông qua cơ chế Dynamic Method Dispatch.',
    ),
    CitationItem(
      documentId: 'doc-java-slide-002',
      documentName: 'Slide_Chuong_4_Da_hinh.pdf',
      page: 15,
      chunkId: 'chunk-slide-p15-02',
      excerpt:
          'Nạp chồng phương thức (Overloading) xảy ra khi biên dịch '
          '(Compile-time) với cùng tên nhưng khác số lượng hoặc kiểu tham số. '
          'Lưu ý: phương thức khai báo static hoặc final không thể bị ghi đè '
          '(override) bởi lớp con.',
    ),
  ];

  static const List<CitationItem> _dbCitations = [
    CitationItem(
      documentId: 'doc-db-001',
      documentName: 'Giao_trinh_CSDL_PTIT.pdf',
      page: 68,
      chunkId: 'chunk-db-p68-01',
      excerpt:
          'Một lược đồ quan hệ ở dạng chuẩn 3 (3NF) nếu nó đã ở dạng chuẩn 2 '
          '(2NF) và không có thuộc tính không khóa nào phụ thuộc bắc cầu vào '
          'khóa chính.',
    ),
  ];

  static List<ChatSessionModel> _seedSessions() => [
    ChatSessionModel(
      id: 'sess-java-oop-001',
      courseId: 'course-java-oop-001',
      title: 'Tính đa hình (Polymorphism) trong Java',
      lastMessagePreview:
          'Tính đa hình cho phép một đối tượng thực hiện cùng một hành động theo nhiều cách khác nhau...',
      messageCount: 2,
      createdAt: DateTime.utc(2026, 12, 18, 8, 30),
      updatedAt: DateTime.utc(2026, 12, 18, 8, 35),
    ),
    ChatSessionModel(
      id: 'sess-java-oop-002',
      courseId: 'course-java-oop-001',
      title: 'Phân biệt Abstract Class và Interface',
      lastMessagePreview:
          'Abstract Class dùng cho quan hệ is-a có trạng thái chung, Interface mô tả hợp đồng hành vi.',
      messageCount: 4,
      createdAt: DateTime.utc(2026, 12, 19, 14, 10),
      updatedAt: DateTime.utc(2026, 12, 19, 14, 22),
    ),
  ];

  static Map<String, List<ChatMessageModel>> _seedMessages() => {
    'sess-java-oop-001': [
      ChatMessageModel(
        id: 'msg-user-001',
        sessionId: 'sess-java-oop-001',
        role: 'user',
        content:
            'Tính đa hình (Polymorphism) trong Java hoạt động như thế nào? '
            'Cho mình ví dụ ngắn gọn nhé.',
        createdAt: DateTime.utc(2026, 12, 18, 8, 30),
      ),
      ChatMessageModel(
        id: 'msg-assist-001',
        sessionId: 'sess-java-oop-001',
        role: 'assistant',
        content:
            'Tính đa hình cho phép một đối tượng thực hiện cùng một hành động '
            'theo nhiều cách khác nhau, gồm 2 dạng chính:\n'
            '• Compile-time (Overloading): Cùng tên phương thức nhưng khác tham số.\n'
            '• Runtime (Overriding): Lớp con ghi đè phương thức của lớp cha.',
        citations: [sampleCitations.first],
        feedback: ChatFeedbackType.helpful,
        createdAt: DateTime.utc(2026, 12, 18, 8, 30, 4),
      ),
    ],
    'sess-java-oop-002': [
      ChatMessageModel(
        id: 'msg-user-002',
        sessionId: 'sess-java-oop-002',
        role: 'user',
        content: 'Khi nào nên dùng Abstract Class thay vì Interface?',
        createdAt: DateTime.utc(2026, 12, 19, 14, 10),
      ),
    ],
  };

  Future<void> _maybeWaitAndThrow() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (simulateError) {
      throw const TutorRepositoryException(
        statusCode: 503,
        message: 'Không thể kết nối tới máy chủ AI. Vui lòng thử lại.',
      );
    }
  }

  List<CitationItem> _resolveCitations(ChatRequest request) {
    final pool = request.courseId == 'course-db-002'
        ? _dbCitations
        : sampleCitations;
    final selectedIds = request.documentIds;
    if (selectedIds == null || selectedIds.isEmpty) {
      return List<CitationItem>.unmodifiable(pool);
    }
    final filtered = pool
        .where((citation) => selectedIds.contains(citation.documentId))
        .toList(growable: false);
    return List<CitationItem>.unmodifiable(filtered.isEmpty ? pool : filtered);
  }

  @override
  Future<ChatResponse> ask(ChatRequest request) async {
    await _maybeWaitAndThrow();
    final citations = _resolveCitations(request);
    final sessionId = request.sessionId ?? 'sess-java-oop-001';

    if (simulateFallback) {
      return ChatResponse(
        sessionId: sessionId,
        messageId: 'msg-assist-fallback-002',
        answer:
            'Hiện không thể kết nối tới mô hình AI (hết quota hoặc mất kết nối). '
            'Dưới đây là các đoạn trích liên quan nhất tìm thấy trong giáo trình '
            'của bạn để tham khảo.',
        citations: citations,
        fallback: true,
      );
    }

    final isDbCourse = request.courseId == 'course-db-002';
    final answer = isDbCourse
        ? 'Chuẩn hóa CSDL giúp loại bỏ dư thừa và bất thường dữ liệu. '
              'Một lược đồ đạt 3NF khi đã đạt 2NF và không còn phụ thuộc bắc '
              'cầu giữa các thuộc tính không khóa với khóa chính.'
        : 'Tính đa hình (Polymorphism) cho phép một đối tượng thực hiện cùng '
              'một hành động theo nhiều cách khác nhau, gồm 2 dạng chính:\n\n'
              '• Compile-time (Overloading): Cùng tên phương thức nhưng khác '
              'tham số.\n'
              '• Runtime (Overriding): Lớp con ghi đè phương thức của lớp cha; '
              'JVM xác định hàm chạy thực tế qua Dynamic Method Dispatch.';

    return ChatResponse(
      sessionId: sessionId,
      messageId: 'msg-assist-001',
      answer: answer,
      citations: citations,
      fallback: false,
    );
  }

  @override
  Future<List<ChatSessionModel>> getSessions({String? courseId}) async {
    await _maybeWaitAndThrow();
    if (courseId == null) {
      return List<ChatSessionModel>.unmodifiable(_sessions);
    }
    return List<ChatSessionModel>.unmodifiable(
      _sessions.where((session) => session.courseId == courseId),
    );
  }

  @override
  Future<List<ChatMessageModel>> getSessionMessages(String sessionId) async {
    await _maybeWaitAndThrow();
    final messages = _messagesBySession[sessionId];
    if (messages == null) {
      throw const TutorRepositoryException(
        statusCode: 404,
        message: 'Không tìm thấy phiên hỏi đáp.',
      );
    }
    return List<ChatMessageModel>.unmodifiable(messages);
  }

  @override
  Future<ChatMessageModel> submitFeedback({
    required String messageId,
    required ChatFeedbackType feedback,
  }) async {
    await _maybeWaitAndThrow();
    for (final entry in _messagesBySession.entries) {
      final index = entry.value.indexWhere((m) => m.id == messageId);
      if (index != -1) {
        final updated = entry.value[index].copyWith(feedback: feedback);
        entry.value[index] = updated;
        return updated;
      }
    }
    throw const TutorRepositoryException(
      statusCode: 404,
      message: 'Không tìm thấy tin nhắn cần đánh giá.',
    );
  }

  @override
  Future<ChatSessionModel> renameSession({
    required String sessionId,
    required String title,
  }) async {
    await _maybeWaitAndThrow();
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) {
      throw const TutorRepositoryException(
        statusCode: 404,
        message: 'Không tìm thấy phiên hỏi đáp.',
      );
    }
    final updated = _sessions[idx].copyWith(
      title: title.trim(),
      updatedAt: DateTime.now().toUtc(),
    );
    _sessions[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteSession(String sessionId) async {
    await _maybeWaitAndThrow();
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) {
      throw const TutorRepositoryException(
        statusCode: 404,
        message: 'Không tìm thấy phiên hỏi đáp.',
      );
    }
    _sessions.removeAt(idx);
    _messagesBySession.remove(sessionId);
  }

  @override
  Future<void> reindexDocument(
    String documentId, {
    String? embeddingProvider,
  }) async {
    await _maybeWaitAndThrow();
    reindexedDocumentIds.add(documentId);
  }
}
