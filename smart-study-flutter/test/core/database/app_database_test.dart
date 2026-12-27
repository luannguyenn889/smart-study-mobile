import 'package:drift/drift.dart';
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
        createdAt: 1,
        updatedAt: 1,
      ),
    ]);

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
    expect((await database.chatSessionsForUser('user-b')).single.title, 'B');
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
}
