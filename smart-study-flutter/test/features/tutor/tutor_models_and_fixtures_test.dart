import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/features/flashcards/data/fake_flashcard_repository.dart';
import 'package:smart_study_flutter/features/flashcards/data/models/flashcard_models.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';

Map<String, dynamic> _readJsonMap(String name) {
  final raw = File('test/fixtures/$name').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

List<dynamic> _readJsonList(String name) {
  final raw = File('test/fixtures/$name').readAsStringSync();
  return jsonDecode(raw) as List<dynamic>;
}

void main() {
  group('Tutor JSON fixtures & models', () {
    test('parses chat_response.json and round-trips toJson', () {
      final json = _readJsonMap('chat_response.json');
      final response = ChatResponse.fromJson(json);

      expect(response.sessionId, 'sess-java-oop-001');
      expect(response.messageId, 'msg-assist-001');
      expect(response.fallback, isFalse);
      expect(response.citations, hasLength(2));
      expect(response.citations.first.documentName, 'Giao_trinh_Java_OOP_PTIT.pdf');
      expect(response.citations.first.page, 42);
      expect(ChatResponse.fromJson(response.toJson()), response);
    });

    test('parses chat_response_fallback.json keeping citations', () {
      final json = _readJsonMap('chat_response_fallback.json');
      final response = ChatResponse.fromJson(json);

      expect(response.fallback, isTrue);
      expect(response.citations, hasLength(1));
      expect(response.citations.first.page, 42);
    });

    test('parses chat_sessions_response.json and chat_messages_response.json', () {
      final sessions = _readJsonList('chat_sessions_response.json')
          .map((e) => ChatSessionModel.fromJson(e as Map<String, dynamic>))
          .toList();
      expect(sessions, hasLength(2));
      expect(ChatSessionModel.fromJson(sessions.first.toJson()), sessions.first);

      final messages = _readJsonList('chat_messages_response.json')
          .map((e) => ChatMessageModel.fromJson(e as Map<String, dynamic>))
          .toList();
      expect(messages, hasLength(2));
      expect(messages[0].isUser, isTrue);
      expect(messages[0].citations, isNull);
      expect(messages[1].isAssistant, isTrue);
      expect(messages[1].feedback, ChatFeedbackType.helpful);
      expect(ChatMessageModel.fromJson(messages[1].toJson()), messages[1]);
    });
  });

  group('Flashcards fixtures & SM-2 fake repository', () {
    test('parses flashcards_review_response.json and round-trips toJson', () {
      final cards = _readJsonList('flashcards_review_response.json')
          .map((e) => FlashcardModel.fromJson(e as Map<String, dynamic>))
          .toList();

      expect(cards, hasLength(3));
      expect(cards.first.sourceDocumentId, 'doc-java-oop-001');
      expect(cards.first.sourcePage, 28);
      expect(FlashcardModel.fromJson(cards.first.toJson()), cards.first);
    });

    test('FakeFlashcardRepository applies SM-2 scheduling for all 4 ratings', () async {
      final fixedNow = DateTime.utc(2026, 12, 21, 10);
      final repo = FakeFlashcardRepository(clock: () => fixedNow);

      final againCard = await repo.reviewFlashcard(
        flashcardId: 'fc-java-001',
        rating: FlashcardRating.again,
      );
      expect(againCard.repetitions, 0);
      expect(againCard.easeFactor, 2.3);
      expect(againCard.nextReviewAt, fixedNow.add(const Duration(minutes: 10)));

      final hardCard = await repo.reviewFlashcard(
        flashcardId: 'fc-java-003',
        rating: FlashcardRating.hard,
      );
      expect(hardCard.repetitions, 1);
      expect(hardCard.easeFactor, 2.2);
      expect(hardCard.intervalDays, 1);

      final goodCard = await repo.reviewFlashcard(
        flashcardId: 'fc-java-002',
        rating: FlashcardRating.good,
      );
      expect(goodCard.repetitions, 2);
      expect(goodCard.intervalDays, 6);
      expect(goodCard.nextReviewAt, fixedNow.add(const Duration(days: 6)));

      final generated = await repo.generateFlashcards(
        const FlashcardGenerateRequest(
          courseId: 'course-java-oop-001',
          numCards: 2,
        ),
      );
      final easyCard = await repo.reviewFlashcard(
        flashcardId: generated.first.id,
        rating: FlashcardRating.easy,
      );
      expect(easyCard.repetitions, 1);
      expect(easyCard.intervalDays, 4);
      expect(easyCard.easeFactor, 2.65);
    });
  });

  group('Shared handover fixtures for TV1 (Quiz) & TV2 (Progress)', () {
    test('quiz_generate_response.json matches QuizResponse contract', () {
      final json = _readJsonMap('quiz_generate_response.json');
      expect(json['id'], isA<String>());
      expect(json['course_id'], isA<String>());
      final questions = json['questions'] as List<dynamic>;
      expect(questions, hasLength(5));
      for (final rawQ in questions) {
        final q = rawQ as Map<String, dynamic>;
        expect(q['id'], isA<String>());
        expect(q['prompt'], isA<String>());
        expect((q['options'] as List<dynamic>), hasLength(4));
      }
    });

    test('quiz_submit_response.json matches QuizSubmitResponse contract', () {
      final json = _readJsonMap('quiz_submit_response.json');
      expect(json['score'], 80.0);
      expect(json['correct_count'], 4);
      expect(json['total_questions'], 5);
      final review = json['review'] as List<dynamic>;
      expect(review, hasLength(5));
      expect(review.where((e) => (e as Map)['is_correct'] == true), hasLength(4));
      expect(review.where((e) => (e as Map)['is_correct'] == false), hasLength(1));
      for (final item in review) {
        final r = item as Map<String, dynamic>;
        expect(r['explanation'], isA<String>());
        expect(r['source_document_name'], isA<String>());
        expect(r['source_page'], isA<int>());
      }
    });

    test('progress_summary_response.json matches ProgressSummaryResponse contract', () {
      final json = _readJsonMap('progress_summary_response.json');
      expect(json['total_courses'], isA<int>());
      expect(json['total_documents_ready'], isA<int>());
      expect(json['total_quizzes_taken'], isA<int>());
      expect(json['average_quiz_score'], isA<num>());
      expect(json['due_flashcards_count'], isA<int>());
      expect((json['courses'] as List<dynamic>), isNotEmpty);
      expect((json['weak_topics'] as List<dynamic>), isNotEmpty);
    });
  });
}
