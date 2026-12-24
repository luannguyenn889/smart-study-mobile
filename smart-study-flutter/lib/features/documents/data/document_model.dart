import 'package:flutter/foundation.dart';

enum DocumentStatus {
  uploaded('UPLOADED'),
  processing('PROCESSING'),
  ready('READY'),
  failed('FAILED');

  const DocumentStatus(this.apiValue);

  final String apiValue;

  static DocumentStatus fromApiValue(String value) => values.firstWhere(
    (status) => status.apiValue == value.toUpperCase(),
    orElse: () => DocumentStatus.uploaded,
  );

  bool get isProcessing =>
      this == DocumentStatus.uploaded || this == DocumentStatus.processing;
}

@immutable
class DocumentModel {
  const DocumentModel({
    required this.id,
    required this.userId,
    required this.courseId,
    required this.filename,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.chunkCount,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.errorMessage,
  });

  final String id;
  final String userId;
  final String courseId;
  final String filename;
  final int fileSizeBytes;
  final int pageCount;
  final int chunkCount;
  final DocumentStatus status;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory DocumentModel.fromJson(Map<String, dynamic> json) => DocumentModel(
    id: json['id'] as String,
    userId: json['user_id'] as String? ?? '',
    courseId: json['course_id'] as String,
    filename: json['filename'] as String,
    fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
    pageCount: (json['page_count'] as num?)?.toInt() ?? 0,
    chunkCount: (json['chunk_count'] as num?)?.toInt() ?? 0,
    status: DocumentStatus.fromApiValue(json['status'] as String),
    errorMessage: json['error_message'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  factory DocumentModel.fromStatusJson(
    Map<String, dynamic> json, {
    required String userId,
    required String courseId,
    required int fileSizeBytes,
    required DateTime createdAt,
  }) => DocumentModel(
    id: json['id'] as String,
    userId: userId,
    courseId: courseId,
    filename: json['filename'] as String,
    fileSizeBytes: fileSizeBytes,
    pageCount: (json['page_count'] as num?)?.toInt() ?? 0,
    chunkCount: (json['chunk_count'] as num?)?.toInt() ?? 0,
    status: DocumentStatus.fromApiValue(json['status'] as String),
    errorMessage: json['error_message'] as String?,
    createdAt: createdAt,
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'course_id': courseId,
    'filename': filename,
    'file_size_bytes': fileSizeBytes,
    'page_count': pageCount,
    'chunk_count': chunkCount,
    'status': status.apiValue,
    'error_message': errorMessage,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}
