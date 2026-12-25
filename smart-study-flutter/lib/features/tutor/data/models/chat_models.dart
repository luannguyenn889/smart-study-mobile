import 'package:flutter/foundation.dart';

import 'citation_item.dart';

/// Mức phản hồi chất lượng câu trả lời AI (`ChatFeedbackRequest.feedback`).
enum ChatFeedbackType {
  helpful('helpful'),
  unhelpful('unhelpful');

  const ChatFeedbackType(this.apiValue);

  final String apiValue;

  static ChatFeedbackType? fromApiValue(String? value) {
    if (value == null) return null;
    for (final item in values) {
      if (item.apiValue == value) return item;
    }
    return null;
  }
}

/// Payload gửi tới `POST /api/v1/chat`.
@immutable
class ChatRequest {
  const ChatRequest({
    required this.question,
    required this.courseId,
    this.documentIds,
    this.sessionId,
    this.topK,
    this.model,
    this.embeddingProvider,
  }) : assert(question.length > 0 && question.length <= 4000),
       assert(topK == null || (topK >= 1 && topK <= 15));

  final String question;
  final String courseId;
  final List<String>? documentIds;
  final String? sessionId;
  final int? topK;
  final String? model;
  final String? embeddingProvider;

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'course_id': courseId,
      if (documentIds != null) 'document_ids': documentIds,
      if (sessionId != null) 'session_id': sessionId,
      if (topK != null) 'top_k': topK,
      if (model != null) 'model': model,
      if (embeddingProvider != null) 'embedding_provider': embeddingProvider,
    };
  }

  factory ChatRequest.fromJson(Map<String, dynamic> json) {
    final rawDocIds = json['document_ids'] as List<dynamic>?;
    return ChatRequest(
      question: json['question'] as String,
      courseId: json['course_id'] as String,
      documentIds: rawDocIds?.map((e) => e as String).toList(growable: false),
      sessionId: json['session_id'] as String?,
      topK: (json['top_k'] as num?)?.toInt(),
      model: json['model'] as String?,
      embeddingProvider: json['embedding_provider'] as String?,
    );
  }

  ChatRequest copyWith({
    String? question,
    String? courseId,
    List<String>? documentIds,
    String? sessionId,
    int? topK,
    String? model,
    String? embeddingProvider,
  }) {
    return ChatRequest(
      question: question ?? this.question,
      courseId: courseId ?? this.courseId,
      documentIds: documentIds ?? this.documentIds,
      sessionId: sessionId ?? this.sessionId,
      topK: topK ?? this.topK,
      model: model ?? this.model,
      embeddingProvider: embeddingProvider ?? this.embeddingProvider,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatRequest &&
            runtimeType == other.runtimeType &&
            question == other.question &&
            courseId == other.courseId &&
            listEquals(documentIds, other.documentIds) &&
            sessionId == other.sessionId &&
            topK == other.topK &&
            model == other.model &&
            embeddingProvider == other.embeddingProvider;
  }

  @override
  int get hashCode => Object.hash(
    question,
    courseId,
    documentIds == null ? null : Object.hashAll(documentIds!),
    sessionId,
    topK,
    model,
    embeddingProvider,
  );
}

/// Phản hồi từ `POST /api/v1/chat`.
@immutable
class ChatResponse {
  const ChatResponse({
    required this.sessionId,
    required this.messageId,
    required this.answer,
    required this.citations,
    this.fallback = false,
  });

  final String sessionId;
  final String messageId;
  final String answer;
  final List<CitationItem> citations;
  final bool fallback;

  factory ChatResponse.fromJson(Map<String, dynamic> json) {
    final rawCitations = json['citations'] as List<dynamic>? ?? const [];
    return ChatResponse(
      sessionId: json['session_id'] as String,
      messageId: json['message_id'] as String,
      answer: json['answer'] as String,
      citations: rawCitations
          .map((item) => CitationItem.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
      fallback: json['fallback'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'session_id': sessionId,
      'message_id': messageId,
      'answer': answer,
      'citations': citations.map((c) => c.toJson()).toList(growable: false),
      'fallback': fallback,
    };
  }

  ChatResponse copyWith({
    String? sessionId,
    String? messageId,
    String? answer,
    List<CitationItem>? citations,
    bool? fallback,
  }) {
    return ChatResponse(
      sessionId: sessionId ?? this.sessionId,
      messageId: messageId ?? this.messageId,
      answer: answer ?? this.answer,
      citations: citations ?? this.citations,
      fallback: fallback ?? this.fallback,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatResponse &&
            runtimeType == other.runtimeType &&
            sessionId == other.sessionId &&
            messageId == other.messageId &&
            answer == other.answer &&
            listEquals(citations, other.citations) &&
            fallback == other.fallback;
  }

  @override
  int get hashCode => Object.hash(
    sessionId,
    messageId,
    answer,
    Object.hashAll(citations),
    fallback,
  );
}

/// Phiên trò chuyện từ `GET /api/v1/chat/sessions`.
@immutable
class ChatSessionModel {
  const ChatSessionModel({
    required this.id,
    this.courseId,
    required this.title,
    this.lastMessagePreview,
    this.messageCount = 0,
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? courseId;
  final String title;
  final String? lastMessagePreview;
  final int messageCount;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ChatSessionModel.fromJson(Map<String, dynamic> json) {
    return ChatSessionModel(
      id: json['id'] as String,
      courseId: json['course_id'] as String?,
      title: json['title'] as String,
      lastMessagePreview: json['last_message_preview'] as String?,
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      isPinned: json['is_pinned'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'course_id': courseId,
      'title': title,
      if (lastMessagePreview != null)
        'last_message_preview': lastMessagePreview,
      'message_count': messageCount,
      if (isPinned) 'is_pinned': isPinned,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  ChatSessionModel copyWith({
    String? id,
    String? courseId,
    String? title,
    String? lastMessagePreview,
    int? messageCount,
    bool? isPinned,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ChatSessionModel(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      title: title ?? this.title,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      messageCount: messageCount ?? this.messageCount,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatSessionModel &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            courseId == other.courseId &&
            title == other.title &&
            lastMessagePreview == other.lastMessagePreview &&
            messageCount == other.messageCount &&
            isPinned == other.isPinned &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    courseId,
    title,
    lastMessagePreview,
    messageCount,
    isPinned,
    createdAt,
    updatedAt,
  );
}

/// Tin nhắn trong phiên từ `GET /api/v1/chat/sessions/{id}/messages`.
@immutable
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    this.citations,
    this.feedback,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  final String role;
  final String content;
  final List<CitationItem>? citations;
  final ChatFeedbackType? feedback;
  final DateTime createdAt;

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final rawCitations = json['citations'] as List<dynamic>?;
    return ChatMessageModel(
      id: json['id'] as String,
      sessionId: json['session_id'] as String,
      role: json['role'] as String,
      content: json['content'] as String,
      citations: rawCitations
          ?.map((item) => CitationItem.fromJson(item as Map<String, dynamic>))
          .toList(growable: false),
      feedback: ChatFeedbackType.fromApiValue(json['feedback'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'session_id': sessionId,
      'role': role,
      'content': content,
      'citations': citations?.map((c) => c.toJson()).toList(growable: false),
      'feedback': feedback?.apiValue,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  ChatMessageModel copyWith({
    String? id,
    String? sessionId,
    String? role,
    String? content,
    List<CitationItem>? citations,
    ChatFeedbackType? feedback,
    DateTime? createdAt,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      role: role ?? this.role,
      content: content ?? this.content,
      citations: citations ?? this.citations,
      feedback: feedback ?? this.feedback,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatMessageModel &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            sessionId == other.sessionId &&
            role == other.role &&
            content == other.content &&
            listEquals(citations, other.citations) &&
            feedback == other.feedback &&
            createdAt == other.createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    role,
    content,
    citations == null ? null : Object.hashAll(citations!),
    feedback,
    createdAt,
  );
}

/// Payload gửi tới `POST /api/v1/chat/messages/{id}/feedback`.
@immutable
class ChatFeedbackRequest {
  const ChatFeedbackRequest({required this.feedback});

  final ChatFeedbackType feedback;

  Map<String, dynamic> toJson() => {'feedback': feedback.apiValue};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatFeedbackRequest && feedback == other.feedback;

  @override
  int get hashCode => feedback.hashCode;
}
