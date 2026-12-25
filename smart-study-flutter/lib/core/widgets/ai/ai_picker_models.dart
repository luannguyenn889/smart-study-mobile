import 'package:flutter/foundation.dart';

/// Trạng thái xử lý tài liệu PDF đồng bộ với backend `DocumentStatus`.
enum AiDocumentStatus {
  uploaded('UPLOADED', 'Đã tải lên'),
  processing('PROCESSING', 'Đang phân tích'),
  ready('READY', 'Đã phân tích'),
  failed('FAILED', 'Thất bại');

  const AiDocumentStatus(this.apiValue, this.vietnameseLabel);

  final String apiValue;
  final String vietnameseLabel;

  /// Chỉ tài liệu đã phân tích xong (`READY`) mới được phép chọn cho AI / Quiz.
  bool get isSelectable => this == AiDocumentStatus.ready;

  String get disabledHint {
    switch (this) {
      case AiDocumentStatus.ready:
        return '';
      case AiDocumentStatus.processing:
        return 'Đang xử lý nội dung — chưa thể chọn để hỏi AI';
      case AiDocumentStatus.uploaded:
        return 'Chờ phân tích — chỉ chọn được tài liệu đã phân tích xong';
      case AiDocumentStatus.failed:
        return 'Phân tích thất bại — vui lòng tải lại tài liệu';
    }
  }

  static AiDocumentStatus fromApiValue(String value) {
    final upper = value.toUpperCase();
    for (final status in values) {
      if (status.apiValue == upper) return status;
    }
    return AiDocumentStatus.uploaded;
  }
}

/// Dữ liệu môn học rút gọn dùng cho [CourseDocumentPickerSheet].
@immutable
class SelectableCourse {
  const SelectableCourse({
    required this.id,
    required this.name,
    this.description,
    this.documentCount = 0,
    this.colorHex,
  });

  final String id;
  final String name;
  final String? description;
  final int documentCount;
  final String? colorHex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SelectableCourse &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          documentCount == other.documentCount &&
          colorHex == other.colorHex;

  @override
  int get hashCode =>
      Object.hash(id, name, description, documentCount, colorHex);
}

/// Dữ liệu tài liệu rút gọn dùng cho [CourseDocumentPickerSheet].
@immutable
class SelectableDocument {
  const SelectableDocument({
    required this.id,
    required this.courseId,
    required this.filename,
    required this.status,
    required this.pageCount,
    this.chunkCount = 0,
    this.errorMessage,
  });

  final String id;
  final String courseId;
  final String filename;
  final AiDocumentStatus status;
  final int pageCount;
  final int chunkCount;
  final String? errorMessage;

  bool get isSelectable => status.isSelectable;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SelectableDocument &&
          id == other.id &&
          courseId == other.courseId &&
          filename == other.filename &&
          status == other.status &&
          pageCount == other.pageCount &&
          chunkCount == other.chunkCount &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode => Object.hash(
        id,
        courseId,
        filename,
        status,
        pageCount,
        chunkCount,
        errorMessage,
      );
}

/// Kết quả trả về từ [CourseDocumentPickerSheet].
@immutable
class CourseDocumentSelection {
  const CourseDocumentSelection({
    required this.courseId,
    required this.documentIds,
  });

  final String courseId;

  /// Danh sách ID tài liệu `READY` đã chọn. Rỗng nghĩa là dùng toàn bộ tài liệu
  /// `READY` trong môn học đó.
  final List<String> documentIds;

  bool get isAllReadyDocuments => documentIds.isEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourseDocumentSelection &&
          courseId == other.courseId &&
          listEquals(documentIds, other.documentIds);

  @override
  int get hashCode => Object.hash(courseId, Object.hashAll(documentIds));
}
