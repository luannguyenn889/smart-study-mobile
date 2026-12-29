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
  final Map<String, Set<String>> pinnedStore = {};

  @override
  Future<void> clearUserData(String userId) async {
    store.remove(userId);
    pinnedStore.remove(userId);
  }

  @override
  Future<void> clearAllData() async {
    store.clear();
    pinnedStore.clear();
  }

  @override
  Future<List<ChatSessionModel>> readSessions(
    String userId, {
    String? courseId,
  }) async {
    final pinned = pinnedStore[userId] ?? const <String>{};
    final items = (store[userId] ?? const <ChatSessionModel>[])
        .map((s) => s.copyWith(isPinned: pinned.contains(s.id) || s.isPinned))
        .where((s) => courseId == null || s.courseId == courseId)
        .toList();
    return items;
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

  @override
  Future<void> removeSession(String userId, String sessionId) async {
    final list = List<ChatSessionModel>.from(store[userId] ?? const []);
    list.removeWhere((s) => s.id == sessionId);
    store[userId] = list;
    pinnedStore[userId]?.remove(sessionId);
  }

  @override
  Future<Set<String>> readPinnedSessionIds(String userId) async {
    return Set<String>.unmodifiable(pinnedStore[userId] ?? const <String>{});
  }

  @override
  Future<bool> togglePinnedSession(String userId, String sessionId) async {
    final set = pinnedStore.putIfAbsent(userId, () => <String>{});
    final added = set.add(sessionId);
    if (!added) {
      set.remove(sessionId);
    }
    return added;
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

  test('supports accent-insensitive Vietnamese search, pin, rename and delete', () async {
    final cache = _InMemoryChatSessionCache();
    final repo = FakeTutorRepository();
    final vm = TutorSessionsViewModel(
      tutorRepository: repo,
      sessionCache: cache,
      courseRepository: _StubCourseRepo(),
      documentRepository: _StubDocRepo(),
      getUserId: () => 'user-a',
      getSessionGeneration: () => 1,
    );
    addTearDown(vm.dispose);

    await vm.load();
    expect(normalizeVietnameseForSearch('Kế thừa & Đa hình'), 'ke thua & da hinh');

    // Accent-insensitive match on title ("da hinh" matches "Tính đa hình")
    vm.setSearchQuery('da hinh');
    expect(vm.state.filteredSessions, hasLength(1));
    expect(vm.state.filteredSessions.first.id, 'sess-java-oop-001');

    // Accent-insensitive match on preview ("hop dong hanh vi" matches "hợp đồng hành vi")
    vm.setSearchQuery('hop dong hanh vi');
    expect(vm.state.filteredSessions, hasLength(1));
    expect(vm.state.filteredSessions.first.id, 'sess-java-oop-002');
    vm.clearFilters();

    // Pin moves session to the top and persists per user
    final pinned = await vm.togglePinSession('sess-java-oop-001');
    expect(pinned, isTrue);
    expect(vm.state.sessions.first.id, 'sess-java-oop-001');
    expect(vm.state.sessions.first.isPinned, isTrue);
    expect(await cache.readPinnedSessionIds('user-b'), isEmpty);

    // Rename updates title and preserves pinned status
    final renameErr = await vm.renameSession(
      sessionId: 'sess-java-oop-001',
      title: 'Tổng ôn Đa hình',
    );
    expect(renameErr, isNull);
    expect(vm.state.sessions.first.title, 'Tổng ôn Đa hình');
    expect(vm.state.sessions.first.isPinned, isTrue);

    // Delete removes session from state and cache
    final delErr = await vm.deleteSession('sess-java-oop-001');
    expect(delErr, isNull);
    expect(vm.state.sessions.any((s) => s.id == 'sess-java-oop-001'), isFalse);
    expect(await cache.readPinnedSessionIds('user-a'), isEmpty);
  });
}
