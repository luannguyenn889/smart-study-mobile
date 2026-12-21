import 'package:flutter/foundation.dart';

/// 4 mức đánh giá lặp lại ngắt quãng SM-2 (`FlashcardReviewRequest.rating`).
enum FlashcardRating {
  again('again', 'Chưa nhớ'),
  hard('hard', 'Khó'),
  good('good', 'Gần nhớ'),
  easy('easy', 'Rất dễ');

  const FlashcardRating(this.apiValue, this.vietnameseLabel);

  final String apiValue;
  final String vietnameseLabel;

  static FlashcardRating fromApiValue(String value) {
    for (final item in values) {
      if (item.apiValue == value) return item;
    }
    throw FormatException('Unknown FlashcardRating: $value');
  }
}

/// Payload gửi tới `POST /api/v1/flashcards/generate`.
@immutable
class FlashcardGenerateRequest {
  const FlashcardGenerateRequest({
    required this.courseId,
    this.documentIds,
    this.numCards = 5,
  }) : assert(numCards >= 1 && numCards <= 20);

  final String courseId;
  final List<String>? documentIds;
  final int numCards;

  Map<String, dynamic> toJson() {
    return {
      'course_id': courseId,
      if (documentIds != null) 'document_ids': documentIds,
      'num_cards': numCards,
    };
  }

  factory FlashcardGenerateRequest.fromJson(Map<String, dynamic> json) {
    final rawDocIds = json['document_ids'] as List<dynamic>?;
    return FlashcardGenerateRequest(
      courseId: json['course_id'] as String,
      documentIds: rawDocIds?.map((e) => e as String).toList(growable: false),
      numCards: (json['num_cards'] as num?)?.toInt() ?? 5,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FlashcardGenerateRequest &&
            runtimeType == other.runtimeType &&
            courseId == other.courseId &&
            listEquals(documentIds, other.documentIds) &&
            numCards == other.numCards;
  }

  @override
  int get hashCode => Object.hash(
    courseId,
    documentIds == null ? null : Object.hashAll(documentIds!),
    numCards,
  );
}

/// Thẻ ghi nhớ đối chiếu 1-1 với `FlashcardResponse`.
@immutable
class FlashcardModel {
  const FlashcardModel({
    required this.id,
    required this.courseId,
    required this.front,
    required this.back,
    this.sourceDocumentId,
    this.sourcePage,
    required this.easeFactor,
    required this.intervalDays,
    required this.repetitions,
    required this.nextReviewAt,
  });

  final String id;
  final String courseId;
  final String front;
  final String back;
  final String? sourceDocumentId;
  final int? sourcePage;
  final double easeFactor;
  final int intervalDays;
  final int repetitions;
  final DateTime nextReviewAt;

  factory FlashcardModel.fromJson(Map<String, dynamic> json) {
    return FlashcardModel(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      front: json['front'] as String,
      back: json['back'] as String,
      sourceDocumentId: json['source_document_id'] as String?,
      sourcePage: (json['source_page'] as num?)?.toInt(),
      easeFactor: (json['ease_factor'] as num).toDouble(),
      intervalDays: (json['interval_days'] as num).toInt(),
      repetitions: (json['repetitions'] as num).toInt(),
      nextReviewAt: DateTime.parse(json['next_review_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'course_id': courseId,
      'front': front,
      'back': back,
      'source_document_id': sourceDocumentId,
      'source_page': sourcePage,
      'ease_factor': easeFactor,
      'interval_days': intervalDays,
      'repetitions': repetitions,
      'next_review_at': nextReviewAt.toUtc().toIso8601String(),
    };
  }

  FlashcardModel copyWith({
    String? id,
    String? courseId,
    String? front,
    String? back,
    String? sourceDocumentId,
    int? sourcePage,
    double? easeFactor,
    int? intervalDays,
    int? repetitions,
    DateTime? nextReviewAt,
  }) {
    return FlashcardModel(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      front: front ?? this.front,
      back: back ?? this.back,
      sourceDocumentId: sourceDocumentId ?? this.sourceDocumentId,
      sourcePage: sourcePage ?? this.sourcePage,
      easeFactor: easeFactor ?? this.easeFactor,
      intervalDays: intervalDays ?? this.intervalDays,
      repetitions: repetitions ?? this.repetitions,
      nextReviewAt: nextReviewAt ?? this.nextReviewAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FlashcardModel &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            courseId == other.courseId &&
            front == other.front &&
            back == other.back &&
            sourceDocumentId == other.sourceDocumentId &&
            sourcePage == other.sourcePage &&
            easeFactor == other.easeFactor &&
            intervalDays == other.intervalDays &&
            repetitions == other.repetitions &&
            nextReviewAt == other.nextReviewAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    courseId,
    front,
    back,
    sourceDocumentId,
    sourcePage,
    easeFactor,
    intervalDays,
    repetitions,
    nextReviewAt,
  );
}

/// Payload gửi tới `POST /api/v1/flashcards/{id}/review`.
@immutable
class FlashcardReviewRequest {
  const FlashcardReviewRequest({required this.rating});

  final FlashcardRating rating;

  Map<String, dynamic> toJson() => {'rating': rating.apiValue};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FlashcardReviewRequest && rating == other.rating;

  @override
  int get hashCode => rating.hashCode;
}
