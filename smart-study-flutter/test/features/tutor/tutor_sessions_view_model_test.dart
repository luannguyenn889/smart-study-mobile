import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/common/result.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/courses/data/course_repository.dart';
import 'package:smart_study_flutter/features/documents/data/document_model.dart';
import 'package:smart_study_flutter/features/documents/data/document_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/chat_session_cache.dart';
import 'package:smart_study_flutter/features/tutor/data/fake_tutor_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_sessions_view_model.dart';

class _InMemoryChatSessionCache implements ChatSessionCache {
  final Map<String, List<ChatSessionModel>> store = {};

  @override
  Future<void> clearUserData(String userId) async {
    store.remove(userId);
  }

  @override
  Future<List<ChatSessionModel>> readSessions(
    String userId, {
    String? courseId,
  }) async {
    final items = store[userId] ?? const [];
    return items.where((s) => courseId == null || s.courseId == courseId).toList();
  }

  @override
  Future<void> saveSessions(
    String userId,
    List<ChatSessionModel> sessions,
  ) async {
    store[userId] = List<ChatSessionModel>.from(sessions);
  }

  @override
  Future<void> upsertSession(String userId, ChatSessionModel session) async {
    final list = List<ChatSessionModel>.from(store[userId] ?? const []);
    list.removeWhere((s) => s.id == session.id);
    list.insert(0, session);
    store[userId] = list;
  }
}

class _StubCourseRepo implements CourseRepository {
  @override
  Future<Result<void>> delete(String userId, String courseId) async =>
      const Success<void>(null);

  @override
  Future<List<CourseModel>> readCached(String userId) async => const [];

  @override
  Future<Result<List<CourseModel>>> refresh(String userId) async =>
      const Success<List<CourseModel>>([]);

  @override
  Future<Result<CourseModel>> save({
    required String userId,
    required String? courseId,
    required String name,
    required String? description,
    required String? colorHex,
  }) => throw UnimplementedError();
}

class _StubDocRepo implements DocumentRepository {
  @override
  Future<Result<void>> delete(String userId, String documentId) async =>
      const Success<void>(null);

  @override
  Future<List<DocumentModel>> readCached(
    String userId, {
    String? courseId,
  }) async => const [];

  @override
  Future<Result<List<DocumentModel>>> refresh(
    String userId, {
    String? courseId,
  }) async => const Success<List<DocumentModel>>([]);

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
  }) => throw UnimplementedError();

  @override
  Future<Result<List<int>>> readPdf(String documentId) async =>
      const Success<List<int>>(<int>[]);
}

void main() {
  test('shows cached sessions offline and isolates cache between accounts', () async {
    final cache = _InMemoryChatSessionCache();
    await cache.saveSessions('user-a', [
      ChatSessionModel(
        id: 'sess-a-1',
        courseId: 'c1',
        title: 'Phiên riêng của A',
        createdAt: DateTime.utc(2026, 12, 20),
        updatedAt: DateTime.utc(2026, 12, 20),
      ),
    ]);

    // User A sees cached session even when network fails
    final vmA = TutorSessionsViewModel(
      tutorRepository: FakeTutorRepository(simulateError: true),
      sessionCache: cache,
      courseRepository: _StubCourseRepo(),
      documentRepository: _StubDocRepo(),
      getUserId: () => 'user-a',
      getSessionGeneration: () => 1,
    );
    addTearDown(vmA.dispose);
    await vmA.load();

    expect(vmA.state.sessions, hasLength(1));
    expect(vmA.state.sessions.first.title, 'Phiên riêng của A');
    expect(vmA.state.isOfflineCacheShown, isTrue);

    // User B MUST NOT see User A's cached sessions
    final vmB = TutorSessionsViewModel(
      tutorRepository: FakeTutorRepository(simulateError: true),
      sessionCache: cache,
      courseRepository: _StubCourseRepo(),
      documentRepository: _StubDocRepo(),
      getUserId: () => 'user-b',
      getSessionGeneration: () => 2,
    );
    addTearDown(vmB.dispose);
    await vmB.load();

    expect(vmB.state.sessions, isEmpty);
    expect(vmB.state.errorMessage, isNotNull);

    // Clearing User A wipes only A's data
    await cache.clearUserData('user-a');
    expect(await cache.readSessions('user-a'), isEmpty);
  });

  test('filters sessions by search query and course, and clears filters', () async {
    final vm = TutorSessionsViewModel(
      tutorRepository: FakeTutorRepository(),
      sessionCache: _InMemoryChatSessionCache(),
      courseRepository: _StubCourseRepo(),
      documentRepository: _StubDocRepo(),
      getUserId: () => 'user-a',
      getSessionGeneration: () => 1,
    );
    addTearDown(vm.dispose);

    await vm.load();
    final total = vm.state.sessions.length;
    expect(total, greaterThan(0));

    final firstTitle = vm.state.sessions.first.title;
    vm.setSearchQuery(firstTitle.substring(0, 4).toLowerCase());
    expect(vm.state.hasActiveFilters, isTrue);
    expect(
      vm.state.filteredSessions.any((s) => s.title == firstTitle),
      isTrue,
    );

    vm.setSearchQuery('khong_ton_tai_xyz_999');
    expect(vm.state.filteredSessions, isEmpty);

    vm.clearFilters();
    expect(vm.state.hasActiveFilters, isFalse);
    expect(vm.state.filteredSessions, hasLength(total));
  });
}
