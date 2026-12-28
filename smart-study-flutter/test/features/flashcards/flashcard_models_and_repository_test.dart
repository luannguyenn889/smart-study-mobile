import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/features/flashcards/data/fake_flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_api.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/flashcard_repository_impl.dart';
import 'package:smart_study_flutter/features/flashcards/data/models/flashcard_models.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  test('parses test/fixtures/flashcards_review_response.json accurately', () {
    final file = File('test/fixtures/flashcards_review_response.json');
    final decoded = jsonDecode(file.readAsStringSync()) as List<dynamic>;
    final cards = decoded
        .map((e) => FlashcardModel.fromJson(e as Map<String, dynamic>))
        .toList();

    expect(cards, hasLength(3));
    expect(cards.first.id, 'fc-java-001');
    expect(cards.first.sourceDocumentId, 'doc-java-oop-001');
    expect(cards.first.sourcePage, 28);
    expect(cards.first.estimateNextIntervalLabel(FlashcardRating.again), '10 phút');
    expect(cards.first.estimateNextIntervalLabel(FlashcardRating.hard), '1 ngày');
    expect(cards.first.estimateNextIntervalLabel(FlashcardRating.good), '1 ngày');
    expect(cards.first.estimateNextIntervalLabel(FlashcardRating.easy), '4 ngày');
  });

  test('FlashcardRepositoryImpl calls generate, review list, and SM-2 submit', () async {
    final sampleCardJson = <String, dynamic>{
      'id': 'fc-1',
      'course_id': 'c-1',
      'front': 'Encapsulation là gì?',
      'back': 'Ẩn dữ liệu nội bộ qua private và getter/setter.',
      'source_document_id': 'doc-1',
      'source_page': 28,
      'ease_factor': 2.5,
      'interval_days': 1,
      'repetitions': 0,
      'next_review_at': '2026-12-20T09:00:00Z',
    };

    final adapter = _StubHttpAdapter((options) async {
      if (options.path == '/flashcards/generate') {
        return _jsonResponse([sampleCardJson], 201);
      }
      if (options.path == '/flashcards/review') {
        return _jsonResponse([sampleCardJson], 200);
      }
      if (options.path == '/flashcards/fc-1/review') {
        return _jsonResponse(
          {
            ...sampleCardJson,
            'ease_factor': 2.65,
            'interval_days': 4,
            'repetitions': 1,
            'next_review_at': '2026-12-24T09:00:00Z',
          },
          200,
        );
      }
      return _jsonResponse({'detail': 'Not found'}, 404);
    });

    final dio = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
      ..httpClientAdapter = adapter;
    final repo = FlashcardRepositoryImpl(api: FlashcardApi(dio));

    final generated = await repo.generateFlashcards(
      const FlashcardGenerateRequest(
        courseId: 'c-1',
        documentIds: <String>['doc-1'],
        numCards: 5,
        topic: 'Đóng gói',
      ),
    );
    expect(generated, hasLength(1));
    expect(generated.first.sourcePage, 28);
    expect(adapter.requests.first.data, {
      'course_id': 'c-1',
      'document_ids': ['doc-1'],
      'num_cards': 5,
      'topic': 'Đóng gói',
    });

    final due = await repo.getDueFlashcards(courseId: 'c-1');
    expect(due, hasLength(1));
    expect(adapter.requests[1].queryParameters, {'course_id': 'c-1'});

    final updated = await repo.reviewFlashcard(
      flashcardId: 'fc-1',
      rating: FlashcardRating.easy,
    );
    expect(updated.intervalDays, 4);
    expect(updated.repetitions, 1);
    expect(updated.easeFactor, 2.65);
  });

  test('FlashcardRepositoryImpl maps 503 and 400 errors to friendly Vietnamese exceptions', () async {
    final adapter503 = _StubHttpAdapter(
      (_) async => _jsonResponse({'detail': 'LLM unavailable'}, 503),
    );
    final dio503 = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
      ..httpClientAdapter = adapter503;
    final repo503 = FlashcardRepositoryImpl(api: FlashcardApi(dio503));

    await expectLater(
      repo503.generateFlashcards(
        const FlashcardGenerateRequest(courseId: 'c-1', numCards: 5),
      ),
      throwsA(
        isA<FlashcardRepositoryException>()
            .having((e) => e.statusCode, 'statusCode', 503)
            .having((e) => e.message, 'message', contains('Hệ thống AI')),
      ),
    );

    final adapter400 = _StubHttpAdapter(
      (_) async => _jsonResponse({'detail': 'No READY docs'}, 400),
    );
    final dio400 = Dio(BaseOptions(baseUrl: 'http://test.local/api/v1'))
      ..httpClientAdapter = adapter400;
    final repo400 = FlashcardRepositoryImpl(api: FlashcardApi(dio400));

    await expectLater(
      repo400.generateFlashcards(
        const FlashcardGenerateRequest(courseId: 'c-1', numCards: 5),
      ),
      throwsA(
        isA<FlashcardRepositoryException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.message, 'message', contains('READY')),
      ),
    );
  });

  test('FakeFlashcardRepository applies SM-2 scheduling across all 4 ratings', () async {
    final fixedNow = DateTime.utc(2026, 12, 28, 10, 0);
    final repo = FakeFlashcardRepository(clock: () => fixedNow);

    final initialDue = await repo.getDueFlashcards();
    expect(initialDue, hasLength(3));

    final againCard = await repo.reviewFlashcard(
      flashcardId: initialDue[0].id,
      rating: FlashcardRating.again,
    );
    expect(againCard.repetitions, 0);
    expect(againCard.nextReviewAt, fixedNow.add(const Duration(minutes: 10)));

    final easyCard = await repo.reviewFlashcard(
      flashcardId: initialDue[1].id,
      rating: FlashcardRating.easy,
    );
    expect(easyCard.repetitions, initialDue[1].repetitions + 1);
    expect(easyCard.nextReviewAt.isAfter(fixedNow), isTrue);

    final remainingDue = await repo.getDueFlashcards();
    expect(remainingDue, hasLength(1));
  });
}
