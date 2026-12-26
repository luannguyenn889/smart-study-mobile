import 'package:flutter/foundation.dart';

import '../../tutor/data/models/citation_item.dart';

enum QuizDifficulty {
  mixed('mixed', 'Hỗn hợp'),
  easy('easy', 'Dễ'),
  medium('medium', 'Trung bình'),
  hard('hard', 'Khó');

  const QuizDifficulty(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

@immutable
class QuizGenerateRequest {
  const QuizGenerateRequest({
    required this.courseId,
    required this.numQuestions,
    this.documentIds,
    this.topic,
    this.difficulty = QuizDifficulty.mixed,
  });

  final String courseId;
  final List<String>? documentIds;
  final String? topic;
  final int numQuestions;
  final QuizDifficulty difficulty;

  Map<String, dynamic> toJson() {
    final trimmedTopic = topic?.trim();
    return <String, dynamic>{
      'course_id': courseId,
      if (documentIds != null && documentIds!.isNotEmpty)
        'document_ids': documentIds,
      if (trimmedTopic != null && trimmedTopic.isNotEmpty)
        'topic': trimmedTopic,
      'num_questions': numQuestions,
      'difficulty': difficulty.apiValue,
    };
  }
}

@immutable
class QuizQuestionModel {
  const QuizQuestionModel({
    required this.id,
    required this.prompt,
    required this.options,
    this.topic,
  });

  final String id;
  final String prompt;
  final List<String> options;
  final String? topic;

  factory QuizQuestionModel.fromJson(Map<String, dynamic> json) {
    final rawOptions = (json['options'] as List<dynamic>? ?? const <dynamic>[]);
    return QuizQuestionModel(
      id: json['id'] as String,
      prompt: json['prompt'] as String,
      options: rawOptions.map((item) => item.toString()).toList(growable: false),
      topic: json['topic'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'prompt': prompt,
      'options': options,
      'topic': topic,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is QuizQuestionModel &&
            other.id == id &&
            other.prompt == prompt &&
            listEquals(other.options, options) &&
            other.topic == topic);
  }

  @override
  int get hashCode => Object.hash(id, prompt, Object.hashAll(options), topic);
}

@immutable
class QuizModel {
  const QuizModel({
    required this.id,
    required this.courseId,
    required this.title,
    required this.createdAt,
    required this.questions,
    this.topic,
    this.attemptCount = 0,
    this.latestScore,
    this.bestScore,
  });

  final String id;
  final String courseId;
  final String title;
  final String? topic;
  final DateTime createdAt;
  final List<QuizQuestionModel> questions;
  final int attemptCount;
  final double? latestScore;
  final double? bestScore;

  factory QuizModel.fromJson(Map<String, dynamic> json) {
    final rawQuestions =
        (json['questions'] as List<dynamic>? ?? const <dynamic>[]);
    return QuizModel(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      title: json['title'] as String,
      topic: json['topic'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      questions: rawQuestions
          .map(
            (item) => QuizQuestionModel.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
      attemptCount: (json['attempt_count'] as num?)?.toInt() ?? 0,
      latestScore: (json['latest_score'] as num?)?.toDouble(),
      bestScore: (json['best_score'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'course_id': courseId,
      'title': title,
      'topic': topic,
      'created_at': createdAt.toUtc().toIso8601String(),
      'questions': questions.map((q) => q.toJson()).toList(growable: false),
      'attempt_count': attemptCount,
      'latest_score': latestScore,
      'best_score': bestScore,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is QuizModel &&
            other.id == id &&
            other.courseId == courseId &&
            other.title == title &&
            other.topic == topic &&
            other.createdAt == createdAt &&
            other.attemptCount == attemptCount &&
            other.latestScore == latestScore &&
            other.bestScore == bestScore &&
            listEquals(other.questions, questions));
  }

  @override
  int get hashCode => Object.hash(
        id,
        courseId,
        title,
        topic,
        createdAt,
        attemptCount,
        latestScore,
        bestScore,
        Object.hashAll(questions),
      );
}

@immutable
class QuizSubmitAnswer {
  const QuizSubmitAnswer({
    required this.questionId,
    required this.selectedIndex,
  });

  final String questionId;
  final int selectedIndex;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'question_id': questionId,
      'selected_index': selectedIndex,
    };
  }
}

@immutable
class QuestionReviewModel {
  const QuestionReviewModel({
    required this.questionId,
    required this.prompt,
    required this.options,
    required this.selectedIndex,
    required this.correctIndex,
    required this.isCorrect,
    required this.explanation,
    this.sourceDocumentId,
    this.sourceDocumentName,
    this.sourcePage,
  });

  final String questionId;
  final String prompt;
  final List<String> options;
  final int selectedIndex;
  final int correctIndex;
  final bool isCorrect;
  final String explanation;
  final String? sourceDocumentId;
  final String? sourceDocumentName;
  final int? sourcePage;

  bool get hasSource =>
      sourceDocumentId != null &&
      sourceDocumentId!.isNotEmpty &&
      sourceDocumentName != null &&
      sourceDocumentName!.isNotEmpty &&
      sourcePage != null;

  CitationItem? toCitationItem() {
    if (!hasSource) return null;
    return CitationItem(
      documentId: sourceDocumentId!,
      documentName: sourceDocumentName!,
      page: sourcePage!,
      chunkId: 'quiz-$questionId',
      excerpt: explanation.isNotEmpty ? explanation : prompt,
    );
  }

  factory QuestionReviewModel.fromJson(Map<String, dynamic> json) {
    final rawOptions = (json['options'] as List<dynamic>? ?? const <dynamic>[]);
    return QuestionReviewModel(
      questionId: json['question_id'] as String,
      prompt: json['prompt'] as String,
      options: rawOptions.map((item) => item.toString()).toList(growable: false),
      selectedIndex: (json['selected_index'] as num).toInt(),
      correctIndex: (json['correct_index'] as num).toInt(),
      isCorrect: json['is_correct'] as bool,
      explanation: (json['explanation'] as String?) ?? '',
      sourceDocumentId: json['source_document_id'] as String?,
      sourceDocumentName: json['source_document_name'] as String?,
      sourcePage: (json['source_page'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'question_id': questionId,
      'prompt': prompt,
      'options': options,
      'selected_index': selectedIndex,
      'correct_index': correctIndex,
      'is_correct': isCorrect,
      'explanation': explanation,
      'source_document_id': sourceDocumentId,
      'source_document_name': sourceDocumentName,
      'source_page': sourcePage,
    };
  }
}

@immutable
class QuizSubmitResultModel {
  const QuizSubmitResultModel({
    required this.attemptId,
    required this.quizId,
    required this.score,
    required this.correctCount,
    required this.totalQuestions,
    required this.review,
  });

  final String attemptId;
  final String quizId;
  final double score;
  final int correctCount;
  final int totalQuestions;
  final List<QuestionReviewModel> review;

  factory QuizSubmitResultModel.fromJson(Map<String, dynamic> json) {
    final rawReview = (json['review'] as List<dynamic>? ?? const <dynamic>[]);
    return QuizSubmitResultModel(
      attemptId: json['attempt_id'] as String,
      quizId: json['quiz_id'] as String,
      score: (json['score'] as num).toDouble(),
      correctCount: (json['correct_count'] as num).toInt(),
      totalQuestions: (json['total_questions'] as num).toInt(),
      review: rawReview
          .map(
            (item) => QuestionReviewModel.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attempt_id': attemptId,
      'quiz_id': quizId,
      'score': score,
      'correct_count': correctCount,
      'total_questions': totalQuestions,
      'review': review.map((item) => item.toJson()).toList(growable: false),
    };
  }
}

@immutable
class QuizResultArgs {
  const QuizResultArgs({
    required this.quiz,
    required this.result,
    required this.elapsedSeconds,
  });

  final QuizModel quiz;
  final QuizSubmitResultModel result;
  final int elapsedSeconds;
}
