import 'package:flutter/foundation.dart';

/// Trích dẫn nguồn gắn trực tiếp từ metadata chunk của backend (`CitationItem`).
@immutable
class CitationItem {
  const CitationItem({
    required this.documentId,
    required this.documentName,
    required this.page,
    required this.chunkId,
    required this.excerpt,
  });

  final String documentId;
  final String documentName;
  final int page;
  final String chunkId;
  final String excerpt;

  factory CitationItem.fromJson(Map<String, dynamic> json) {
    return CitationItem(
      documentId: json['document_id'] as String,
      documentName: json['document_name'] as String,
      page: (json['page'] as num).toInt(),
      chunkId: json['chunk_id'] as String,
      excerpt: json['excerpt'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'document_id': documentId,
      'document_name': documentName,
      'page': page,
      'chunk_id': chunkId,
      'excerpt': excerpt,
    };
  }

  CitationItem copyWith({
    String? documentId,
    String? documentName,
    int? page,
    String? chunkId,
    String? excerpt,
  }) {
    return CitationItem(
      documentId: documentId ?? this.documentId,
      documentName: documentName ?? this.documentName,
      page: page ?? this.page,
      chunkId: chunkId ?? this.chunkId,
      excerpt: excerpt ?? this.excerpt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CitationItem &&
            runtimeType == other.runtimeType &&
            documentId == other.documentId &&
            documentName == other.documentName &&
            page == other.page &&
            chunkId == other.chunkId &&
            excerpt == other.excerpt;
  }

  @override
  int get hashCode =>
      Object.hash(documentId, documentName, page, chunkId, excerpt);

  @override
  String toString() =>
      'CitationItem(documentId: $documentId, documentName: $documentName, page: $page, chunkId: $chunkId)';
}
