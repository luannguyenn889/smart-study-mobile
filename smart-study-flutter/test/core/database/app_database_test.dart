import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/database/app_database.dart';

void main() {
  late AppDatabase database;

  tearDown(() async {
    await database.close();
  });

  test('clearUserData removes only rows owned by that account', () async {
    database = AppDatabase(NativeDatabase.memory());
    await database.saveCourses([
      CachedCoursesCompanion.insert(
        id: 'shared-course',
        userId: 'user-a',
        name: 'A',
        createdAt: 1,
        updatedAt: 1,
      ),
      CachedCoursesCompanion.insert(
        id: 'shared-course',
        userId: 'user-b',
        name: 'B',
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveDocuments([
      CachedDocumentsCompanion.insert(
        id: 'shared-document',
        userId: 'user-a',
        courseId: 'shared-course',
        filename: 'a.pdf',
        fileSizeBytes: 10,
        pageCount: 1,
        chunkCount: 1,
        status: 'READY',
        createdAt: 1,
        updatedAt: 1,
      ),
      CachedDocumentsCompanion.insert(
        id: 'shared-document',
        userId: 'user-b',
        courseId: 'shared-course',
        filename: 'b.pdf',
        fileSizeBytes: 10,
        pageCount: 1,
        chunkCount: 1,
        status: 'READY',
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveChatSessions([
      CachedChatSessionsCompanion.insert(
        id: 'shared-session',
        userId: 'user-a',
        courseId: const Value('shared-course'),
        title: 'A',
        createdAt: 1,
        updatedAt: 1,
      ),
      CachedChatSessionsCompanion.insert(
        id: 'shared-session',
        userId: 'user-b',
        courseId: const Value('shared-course'),
        title: 'B',
        lastMessagePreview: const Value('Preview B'),
        messageCount: const Value(3),
        isPinned: const Value(true),
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveProgressSummary('user-a', {'total_courses': 1});
    await database.saveProgressSummary('user-b', {'total_courses': 2});

    await database.clearUserData('user-a');

    expect(await database.coursesForUser('user-a'), isEmpty);
    expect(await database.documentsForUser('user-a'), isEmpty);
    expect(await database.chatSessionsForUser('user-a'), isEmpty);
    expect(
      (await database.coursesForUser('user-b')).single.id,
      'shared-course',
    );
    expect(
      (await database.documentsForUser('user-b')).single.id,
      'shared-document',
    );
    final userBSession = (await database.chatSessionsForUser('user-b')).single;
    expect(userBSession.title, 'B');
    expect(userBSession.lastMessagePreview, 'Preview B');
    expect(userBSession.messageCount, 3);
    expect(userBSession.isPinned, isTrue);
    expect(await database.progressSummaryForUser('user-a'), isNull);
    expect(await database.progressSummaryForUser('user-b'), {
      'total_courses': 2,
    });
  });

  test('clearAllCache removes every cached entity', () async {
    database = AppDatabase(NativeDatabase.memory());
    await database.saveCourses([
      CachedCoursesCompanion.insert(
        id: 'course',
        userId: 'user-a',
        name: 'Course',
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveDocuments([
      CachedDocumentsCompanion.insert(
        id: 'document',
        userId: 'user-a',
        courseId: 'course',
        filename: 'file.pdf',
        fileSizeBytes: 10,
        pageCount: 1,
        chunkCount: 1,
        status: 'READY',
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveChatSessions([
      CachedChatSessionsCompanion.insert(
        id: 'session',
        userId: 'user-a',
        title: 'Session',
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);
    await database.saveProgressSummary('user-a', {'total_courses': 1});

    await database.clearAllCache();

    expect(await database.coursesForUser('user-a'), isEmpty);
    expect(await database.documentsForUser('user-a'), isEmpty);
    expect(await database.chatSessionsForUser('user-a'), isEmpty);
    expect(await database.progressSummaryForUser('user-a'), isNull);
  });

  test('scoped replace rejects rows belonging to another user', () async {
    database = AppDatabase(NativeDatabase.memory());
    await expectLater(
      database.replaceCoursesForUser('user-a', [
        CachedCoursesCompanion.insert(
          id: 'course',
          userId: 'user-b',
          name: 'Other user course',
          createdAt: 1,
          updatedAt: 1,
        ),
      ]),
      throwsArgumentError,
    );
    expect(await database.coursesForUser('user-a'), isEmpty);
    expect(await database.coursesForUser('user-b'), isEmpty);
  });

  test(
    'migrates version 1 without dropping cached courses or documents',
    () async {
      database = AppDatabase(
        NativeDatabase.memory(
          setup: (db) {
            db.execute('''
            CREATE TABLE cached_courses (
              id TEXT NOT NULL,
              user_id TEXT NOT NULL,
              name TEXT NOT NULL,
              description TEXT,
              color_hex TEXT,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              PRIMARY KEY (user_id, id)
            )
          ''');
            db.execute('''
            CREATE TABLE cached_documents (
              id TEXT NOT NULL,
              user_id TEXT NOT NULL,
              course_id TEXT NOT NULL,
              filename TEXT NOT NULL,
              file_size_bytes INTEGER NOT NULL,
              page_count INTEGER NOT NULL,
              chunk_count INTEGER NOT NULL,
              status TEXT NOT NULL,
              error_message TEXT,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              PRIMARY KEY (user_id, id)
            )
          ''');
            db.execute(
              "INSERT INTO cached_courses VALUES "
              "('course-1', 'user-a', 'Toán', NULL, NULL, 1, 1)",
            );
            db.execute(
              "INSERT INTO cached_documents VALUES "
              "('document-1', 'user-a', 'course-1', 'toan.pdf', "
              "10, 1, 1, 'READY', NULL, 1, 1)",
            );
            db.execute('PRAGMA user_version = 1');
          },
        ),
      );

      expect((await database.coursesForUser('user-a')).single.id, 'course-1');
      expect(
        (await database.documentsForUser('user-a')).single.id,
        'document-1',
      );
      expect(await database.chatSessionsForUser('user-a'), isEmpty);
    },
  );

  test(
    'migrates version 2 chat sessions and creates progress summary cache',
    () async {
      database = AppDatabase(
        NativeDatabase.memory(
          setup: (db) {
            db.execute('''
            CREATE TABLE cached_chat_sessions (
              id TEXT NOT NULL,
              user_id TEXT NOT NULL,
              course_id TEXT,
              title TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              PRIMARY KEY (user_id, id)
            )
          ''');
            db.execute(
              "INSERT INTO cached_chat_sessions VALUES "
              "('session-1', 'user-a', NULL, 'Old session', 1, 2)",
            );
            db.execute('PRAGMA user_version = 2');
          },
        ),
      );

      final session = (await database.chatSessionsForUser('user-a')).single;
      expect(session.title, 'Old session');
      expect(session.lastMessagePreview, isNull);
      expect(session.messageCount, 0);
      expect(session.isPinned, isFalse);
      expect(await database.progressSummaryForUser('user-a'), isNull);
    },
  );
}
