import 'dart:math' as math;

import 'flashcard_repository.dart';
import 'models/flashcard_models.dart';

/// Triển khai giả lập của [FlashcardRepository] với thuật toán SM-2 khớp
/// hàm `apply_spaced_repetition()` ở backend.
class FakeFlashcardRepository implements FlashcardRepository {
  FakeFlashcardRepository({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _cards = _seedCards();

  final DateTime Function() _clock;
  final List<FlashcardModel> _cards;

  static List<FlashcardModel> _seedCards() => [
    FlashcardModel(
      id: 'fc-java-001',
      courseId: 'course-java-oop-001',
      front: 'Encapsulation (Đóng gói) là gì?',
      back:
          'Là kỹ thuật ẩn giấu dữ liệu nội bộ (thuộc tính private) và chỉ '
          'cho phép truy cập qua các phương thức getter/setter public.',
      sourceDocumentId: 'doc-java-oop-001',
      sourcePage: 28,
      easeFactor: 2.5,
      intervalDays: 1,
      repetitions: 0,
      nextReviewAt: DateTime.utc(2026, 12, 20, 9),
    ),
    FlashcardModel(
      id: 'fc-java-002',
      courseId: 'course-java-oop-001',
      front: 'Polymorphism (Đa hình) lúc chạy dựa vào cơ chế nào?',
      back:
          'Dựa vào Dynamic Method Dispatch: JVM chọn phiên bản phương thức '
          'của lớp con tại thời điểm Runtime.',
      sourceDocumentId: 'doc-java-oop-001',
      sourcePage: 42,
      easeFactor: 2.5,
      intervalDays: 1,
      repetitions: 1,
      nextReviewAt: DateTime.utc(2026, 12, 20, 9, 15),
    ),
    FlashcardModel(
      id: 'fc-java-003',
      courseId: 'course-java-oop-001',
      front: 'Phương thức static hoặc final có thể bị ghi đè không?',
      back:
          'Không. static gắn với lớp (method hiding), final khóa không cho '
          'lớp con ghi đè.',
      sourceDocumentId: 'doc-java-slide-002',
      sourcePage: 15,
      easeFactor: 2.35,
      intervalDays: 1,
      repetitions: 0,
      nextReviewAt: DateTime.utc(2026, 12, 20, 9, 30),
    ),
  ];

  static double _round2(double value) => (value * 100).roundToDouble() / 100;

  FlashcardModel _applySm2(FlashcardModel card, FlashcardRating rating) {
    final now = _clock().toUtc();
    if (rating == FlashcardRating.again) {
      final newEf = _round2(math.max(1.3, card.easeFactor - 0.2));
      return card.copyWith(
        easeFactor: newEf,
        intervalDays: 1,
        repetitions: 0,
        nextReviewAt: now.add(const Duration(minutes: 10)),
      );
    }

    final int newReps = card.repetitions + 1;
    final int newInterval;
    final double newEf;

    switch (rating) {
      case FlashcardRating.hard:
        newInterval = math.max(
          1,
          (math.max(1, card.intervalDays) * 1.2).round(),
        );
        newEf = math.max(1.3, card.easeFactor - 0.15);
      case FlashcardRating.easy:
        newInterval = card.repetitions == 0
            ? 4
            : math.max(2, (card.intervalDays * card.easeFactor * 1.3).round());
        newEf = card.easeFactor + 0.15;
      case FlashcardRating.good:
        if (card.repetitions == 0) {
          newInterval = 1;
        } else if (card.repetitions == 1) {
          newInterval = 6;
        } else {
          newInterval = math.max(
            1,
            (card.intervalDays * card.easeFactor).round(),
          );
        }
        newEf = card.easeFactor;
      case FlashcardRating.again:
        throw StateError('Handled above');
    }

    return card.copyWith(
      easeFactor: _round2(newEf),
      intervalDays: newInterval,
      repetitions: newReps,
      nextReviewAt: now.add(Duration(days: newInterval)),
    );
  }

  @override
  Future<List<FlashcardModel>> generateFlashcards(
    FlashcardGenerateRequest request,
  ) async {
    final now = _clock().toUtc();
    final generated = List<FlashcardModel>.generate(request.numCards, (index) {
      final sourceDoc = request.documentIds?.isNotEmpty == true
          ? request.documentIds![index % request.documentIds!.length]
          : 'doc-java-oop-001';
      return FlashcardModel(
        id: 'fc-gen-${now.millisecondsSinceEpoch}-$index',
        courseId: request.courseId,
        front: 'Câu hỏi ôn tập mẫu #${index + 1}',
        back: 'Đáp án ngắn gọn trích xuất từ giáo trình mẫu.',
        sourceDocumentId: sourceDoc,
        sourcePage: 10 + index,
        easeFactor: 2.5,
        intervalDays: 1,
        repetitions: 0,
        nextReviewAt: now,
      );
    });
    _cards.addAll(generated);
    return List<FlashcardModel>.unmodifiable(generated);
  }

  @override
  Future<List<FlashcardModel>> getDueFlashcards({String? courseId}) async {
    final now = _clock().toUtc();
    final due = _cards
        .where((card) {
          final matchesCourse = courseId == null || card.courseId == courseId;
          return matchesCourse && !card.nextReviewAt.isAfter(now);
        })
        .toList(growable: false);
    return List<FlashcardModel>.unmodifiable(due);
  }

  @override
  Future<FlashcardModel> reviewFlashcard({
    required String flashcardId,
    required FlashcardRating rating,
  }) async {
    final index = _cards.indexWhere((card) => card.id == flashcardId);
    if (index == -1) {
      throw const FlashcardRepositoryException(
        statusCode: 404,
        message: 'Không tìm thấy thẻ ghi nhớ.',
      );
    }
    final updated = _applySm2(_cards[index], rating);
    _cards[index] = updated;
    return updated;
  }
}
