import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/database/app_database.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('clearUserData removes only rows owned by that account', () async {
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

    await database.clearUserData('user-a');

    expect(await database.coursesForUser('user-a'), isEmpty);
    expect(await database.documentsForUser('user-a'), isEmpty);
    expect(
      (await database.coursesForUser('user-b')).single.id,
      'shared-course',
    );
    expect(
      (await database.documentsForUser('user-b')).single.id,
      'shared-document',
    );
  });
}
