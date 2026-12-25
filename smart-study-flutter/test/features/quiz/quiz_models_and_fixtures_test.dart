import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/features/quiz/data/quiz_models.dart';

void main() {
  group('Quiz models and JSON fixtures', () {
    test('parses quiz_generate_response.json accurately', () {
      final raw = File('test/fixtures/quiz_generate_response.json')
          .readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;

      final quiz = QuizModel.fromJson(json);

      expect(quiz.id, 'quiz-java-001');
      expect(quiz.courseId, 'course-java-oop-001');
      expect(quiz.title, 'Quiz: Tính đa hình & OOP cơ bản');
      expect(quiz.topic, 'Polymorphism');
      expect(quiz.questions, hasLength(5));
      expect(quiz.questions.first.id, 'q-001');
      expect(quiz.questions.first.options, hasLength(4));
      expect(quiz.questions.first.options.first, 'Method Overloading');

      final roundTrip = QuizModel.fromJson(quiz.toJson());
      expect(roundTrip, quiz);
    });

    test('parses quiz_submit_response.json and converts source to CitationItem',
        () {
      final raw =
          File('test/fixtures/quiz_submit_response.json').readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;

      final result = QuizSubmitResultModel.fromJson(json);

      expect(result.attemptId, 'attempt-java-001');
      expect(result.quizId, 'quiz-java-001');
      expect(result.score, 80.0);
      expect(result.correctCount, 4);
      expect(result.totalQuestions, 5);
      expect(result.review, hasLength(5));

      final wrongItem = result.review.firstWhere((item) => !item.isCorrect);
      expect(wrongItem.questionId, 'q-003');
      expect(wrongItem.selectedIndex, 3);
      expect(wrongItem.correctIndex, 1);

      final citation = wrongItem.toCitationItem();
      expect(citation, isNotNull);
      expect(citation!.documentId, 'doc-java-oop-001');
      expect(citation.documentName, 'Giao_trinh_Java_OOP_PTIT.pdf');
      expect(citation.page, 42);
      expect(citation.excerpt, wrongItem.explanation);
    });
  });
}
