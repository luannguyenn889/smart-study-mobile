import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_picker_models.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/fake_tutor_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_chat_view_model.dart';

class _FakeCourseRepo implements CourseRepository {
  final List<CourseModel> items = [
    CourseModel(
      id: 'course-java-oop-001',
      userId: 'user-a',
      name: 'Java OOP',
      description: 'Lập trình hướng đối tượng',
      colorHex: '#0B63CE',
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    ),
  ];

  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async =>
      items.where((e) => e.userId == userId).toList();

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      Success<List<CourseModel>>(items.where((e) => e.userId == userId).toList());

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) async => Success<CourseModel>(items.first);
}

class _FakeDocumentRepo implements DocumentRepository {
  final List<DocumentModel> items = [
    DocumentModel(
      id: 'doc-java-oop-001',
      userId: 'user-a',
      courseId: 'course-java-oop-001',
      filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
      fileSizeBytes: 102400,
      pageCount: 84,
      chunkCount: 120,
      status: DocumentStatus.ready,
      errorMessage: null,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    ),
  ];

  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async => items.where((e) => e.userId == userId).toList();

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async => Success<List<DocumentModel>>(
    items.where((e) => e.userId == userId).toList(),
  );

  @override
  Future<Result<DocumentModel>> refreshStatus(
    String userId,
    DocumentModel document,
  ) async => Success<DocumentModel>(document);

  @override
  Future<Result<DocumentModel>> upload({
    required String userId,
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) async => Success<DocumentModel>(items.first);

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);
}

void main() {
  group('TutorChatViewModel', () {
    test('sendQuestion appends user + assistant messages with citations', () async {
      final vm = TutorChatViewModel(
        tutorRepository: FakeTutorRepository(),
        courseRepository: _FakeCourseRepo(),
        documentRepository: _FakeDocumentRepo(),
        getUserId: () => 'user-a',
        getSessionGeneration: () => 1,
      );
      addTearDown(vm.dispose);

      await vm.initialize(courseId: 'course-java-oop-001');
      await vm.sendQuestion('Tính đa hình trong Java là gì?');

      expect(vm.state.messages, hasLength(2));
      expect(vm.state.messages[0].isUser, isTrue);
      expect(vm.state.messages[1].isAssistant, isTrue);
      expect(vm.state.messages[1].citations, isNotEmpty);
      expect(vm.state.fallbackMessageIds, isEmpty);
      expect(vm.state.errorMessage, isNull);
    });

    test('tracks fallback responses while preserving citations', () async {
      final vm = TutorChatViewModel(
        tutorRepository: FakeTutorRepository(simulateFallback: true),
        courseRepository: _FakeCourseRepo(),
        documentRepository: _FakeDocumentRepo(),
        getUserId: () => 'user-a',
        getSessionGeneration: () => 1,
      );
      addTearDown(vm.dispose);

      await vm.initialize(courseId: 'course-java-oop-001');
      await vm.sendQuestion('Overriding là gì?');

      final aiMsg = vm.state.messages.last;
      expect(vm.state.fallbackMessageIds.contains(aiMsg.id), isTrue);
      expect(aiMsg.citations, isNotEmpty);
    });

    test('handles error and retries cleanly without duplicate user bubble', () async {
      final repo = FakeTutorRepository(simulateError: true);
      final vm = TutorChatViewModel(
        tutorRepository: repo,
        courseRepository: _FakeCourseRepo(),
        documentRepository: _FakeDocumentRepo(),
        getUserId: () => 'user-a',
        getSessionGeneration: () => 1,
      );
      addTearDown(vm.dispose);

      await vm.initialize(courseId: 'course-java-oop-001');
      await vm.sendQuestion('Dynamic Method Dispatch');
      expect(vm.state.errorMessage, isNotNull);
      expect(vm.state.lastFailedQuestion, 'Dynamic Method Dispatch');

      repo.simulateError = false;
      await vm.retryLastFailed();

      expect(vm.state.errorMessage, isNull);
      expect(vm.state.messages.where((m) => m.isUser), hasLength(1));
      expect(vm.state.messages.where((m) => m.isAssistant), hasLength(1));
    });

    test('submitFeedback updates message feedback state & openCitation emits event', () async {
      final vm = TutorChatViewModel(
        tutorRepository: FakeTutorRepository(),
        courseRepository: _FakeCourseRepo(),
        documentRepository: _FakeDocumentRepo(),
        getUserId: () => 'user-a',
        getSessionGeneration: () => 1,
      );
      addTearDown(vm.dispose);

      final events = <TutorChatEvent>[];
      final sub = vm.events.listen(events.add);
      addTearDown(sub.cancel);

      await vm.initialize(sessionId: 'sess-java-oop-001');
      await vm.submitFeedback('msg-assist-001', ChatFeedbackType.unhelpful);
      expect(
        vm.state.messages.firstWhere((m) => m.id == 'msg-assist-001').feedback,
        ChatFeedbackType.unhelpful,
      );

      vm.applyContextSelection(
        const CourseDocumentSelection(
          courseId: 'course-java-oop-001',
          documentIds: ['doc-java-oop-001'],
        ),
      );
      vm.openCitationPage(
        documentId: 'doc-java-oop-001',
        page: 42,
        excerpt: 'Dynamic Method Dispatch',
      );
      await Future<void>.delayed(Duration.zero);

      final opened = events.whereType<OpenPdfCitationEvent>().single;
      expect(opened.documentId, 'doc-java-oop-001');
      expect(opened.page, 42);
      expect(opened.excerpt, 'Dynamic Method Dispatch');
    });

    test('reindexDocument calls repository, marks processing, and polls back to ready', () async {
      final repo = FakeTutorRepository();
      final vm = TutorChatViewModel(
        tutorRepository: repo,
        courseRepository: _FakeCourseRepo(),
        documentRepository: _FakeDocumentRepo(),
        getUserId: () => 'user-a',
        getSessionGeneration: () => 1,
      );
      addTearDown(vm.dispose);

      await vm.initialize(courseId: 'course-java-oop-001');
      await vm.reindexDocument(
        'doc-java-oop-001',
        pollInterval: const Duration(milliseconds: 20),
      );

      expect(repo.reindexedDocumentIds, ['doc-java-oop-001']);
      expect(
        vm.state.documents.first.status,
        AiDocumentStatus.processing,
      );
      expect(
        vm.state.reindexingDocumentIds.contains('doc-java-oop-001'),
        isTrue,
      );

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(vm.state.documents.first.status, AiDocumentStatus.ready);
      expect(vm.state.reindexingDocumentIds, isEmpty);
    });
  });
}
