import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_study_flutter/core/database/app_database.dart';
import 'package:smart_study_flutter/features/tutor/data/chat_session_cache.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';

void main() {
  late AppDatabase db;
  late DriftChatSessionCache cache;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    db = AppDatabase(NativeDatabase.memory());
    cache = DriftChatSessionCache(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'DriftChatSessionCache persists, filters, pins, isolates users, and clears on logout',
    () async {
      final t1 = DateTime.utc(2026, 12, 20, 8, 0);
      final t2 = DateTime.utc(2026, 12, 20, 9, 0);

      await cache.saveSessions('user-a', [
        ChatSessionModel(
          id: 'sess-1',
          courseId: 'course-1',
          title: 'Hỏi về Đa hình',
          createdAt: t1,
          updatedAt: t1,
        ),
        ChatSessionModel(
          id: 'sess-2',
          courseId: 'course-2',
          title: 'Hỏi về Deadlock',
          createdAt: t2,
          updatedAt: t2,
        ),
      ]);

      await cache.saveSessions('user-b', [
        ChatSessionModel(
          id: 'sess-1',
          courseId: 'course-b',
          title: 'Phiên riêng của B',
          createdAt: t1,
          updatedAt: t1,
        ),
      ]);

      // Reads sorted newest first for user-a
      final allA = await cache.readSessions('user-a');
      expect(allA.map((s) => s.id), ['sess-2', 'sess-1']);

      // Filters by courseId via Drift DAO
      final filteredA = await cache.readSessions(
        'user-a',
        courseId: 'course-1',
      );
      expect(filteredA, hasLength(1));
      expect(filteredA.single.title, 'Hỏi về Đa hình');

      // Pin moves sess-1 to the top for user-a only
      final pinned = await cache.togglePinnedSession('user-a', 'sess-1');
      expect(pinned, isTrue);
      final afterPinA = await cache.readSessions('user-a');
      expect(afterPinA.first.id, 'sess-1');
      expect(afterPinA.first.isPinned, isTrue);
      expect((await cache.readSessions('user-b')).single.isPinned, isFalse);

      // Upsert updates existing session title
      await cache.upsertSession(
        'user-a',
        ChatSessionModel(
          id: 'sess-1',
          courseId: 'course-1',
          title: 'Tổng ôn Đa hình Java',
          createdAt: t1,
          updatedAt: t2.add(const Duration(minutes: 5)),
        ),
      );
      expect(
        (await cache.readSessions('user-a')).first.title,
        'Tổng ôn Đa hình Java',
      );

      // Remove deletes session and pinned flag
      await cache.removeSession('user-a', 'sess-1');
      expect((await cache.readSessions('user-a')).map((s) => s.id), ['sess-2']);
      expect(await cache.readPinnedSessionIds('user-a'), isEmpty);

      // Logout cleanup wipes ONLY user-a, preserving user-b
      await cache.clearUserData('user-a');
      expect(await cache.readSessions('user-a'), isEmpty);
      expect(
        (await cache.readSessions('user-b')).single.title,
        'Phiên riêng của B',
      );
    },
  );
}
