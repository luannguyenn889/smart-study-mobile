import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

class CachedCourses extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get colorHex => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {userId, id};
}

class CachedDocuments extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text()();
  TextColumn get filename => text()();
  IntColumn get fileSizeBytes => integer()();
  IntColumn get pageCount => integer()();
  IntColumn get chunkCount => integer()();
  TextColumn get status => text()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {userId, id};
}

class CachedChatSessions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get courseId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get lastMessagePreview => text().nullable()();
  IntColumn get messageCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {userId, id};
}

class CachedProgressSummaries extends Table {
  TextColumn get userId => text()();
  TextColumn get summaryJson => text()();
  IntColumn get cachedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

@DriftDatabase(
  tables: [
    CachedCourses,
    CachedDocuments,
    CachedChatSessions,
    CachedProgressSummaries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.createTable(cachedChatSessions);
      }
      if (from >= 2 && from < 3) {
        await migrator.addColumn(
          cachedChatSessions,
          cachedChatSessions.lastMessagePreview,
        );
        await migrator.addColumn(
          cachedChatSessions,
          cachedChatSessions.messageCount,
        );
        await migrator.addColumn(
          cachedChatSessions,
          cachedChatSessions.isPinned,
        );
      }
      if (from < 3) {
        await migrator.createTable(cachedProgressSummaries);
      }
    },
  );

  Future<List<CachedCourse>> coursesForUser(String userId) {
    return (select(
      cachedCourses,
    )..where((row) => row.userId.equals(userId))).get();
  }

  Future<void> saveCourses(List<CachedCoursesCompanion> rows) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(cachedCourses, rows);
    });
  }

  Future<void> replaceCoursesForUser(
    String userId,
    List<CachedCoursesCompanion> rows,
  ) async {
    if (rows.any((row) => !row.userId.present || row.userId.value != userId)) {
      throw ArgumentError.value(
        rows,
        'rows',
        'Every cached course must belong to userId.',
      );
    }
    await transaction(() async {
      await (delete(
        cachedCourses,
      )..where((row) => row.userId.equals(userId))).go();
      await batch((batch) {
        batch.insertAllOnConflictUpdate(cachedCourses, rows);
      });
    });
  }

  Future<void> saveCourse(CachedCoursesCompanion row) {
    return into(cachedCourses).insertOnConflictUpdate(row);
  }

  Future<void> deleteCourse(String userId, String courseId) async {
    await (delete(cachedChatSessions)..where(
          (row) => row.userId.equals(userId) & row.courseId.equals(courseId),
        ))
        .go();
    await (delete(cachedDocuments)..where(
          (row) => row.userId.equals(userId) & row.courseId.equals(courseId),
        ))
        .go();
    await (delete(cachedCourses)
          ..where((row) => row.userId.equals(userId) & row.id.equals(courseId)))
        .go();
  }

  Future<List<CachedDocument>> documentsForUser(
    String userId, {
    String? courseId,
  }) {
    final query = select(cachedDocuments)
      ..where((row) => row.userId.equals(userId));
    if (courseId != null) {
      query.where((row) => row.courseId.equals(courseId));
    }
    query.orderBy([(row) => OrderingTerm.desc(row.createdAt)]);
    return query.get();
  }

  Future<void> saveDocuments(List<CachedDocumentsCompanion> rows) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(cachedDocuments, rows);
    });
  }

  Future<void> replaceDocumentsForUser(
    String userId,
    List<CachedDocumentsCompanion> rows, {
    String? courseId,
  }) async {
    if (rows.any(
      (row) =>
          !row.userId.present ||
          row.userId.value != userId ||
          (courseId != null &&
              (!row.courseId.present || row.courseId.value != courseId)),
    )) {
      throw ArgumentError.value(
        rows,
        'rows',
        'Every cached document must match the requested user and course.',
      );
    }
    await transaction(() async {
      final query = delete(cachedDocuments)
        ..where((row) => row.userId.equals(userId));
      if (courseId != null) {
        query.where((row) => row.courseId.equals(courseId));
      }
      await query.go();
      await batch((batch) {
        batch.insertAllOnConflictUpdate(cachedDocuments, rows);
      });
    });
  }

  Future<void> saveDocument(CachedDocumentsCompanion row) {
    return into(cachedDocuments).insertOnConflictUpdate(row);
  }

  Future<void> deleteDocument(String userId, String documentId) {
    return (delete(cachedDocuments)..where(
          (row) => row.userId.equals(userId) & row.id.equals(documentId),
        ))
        .go();
  }

  Future<List<CachedChatSession>> chatSessionsForUser(
    String userId, {
    String? courseId,
  }) {
    final query = select(cachedChatSessions)
      ..where((row) => row.userId.equals(userId));
    if (courseId != null) {
      query.where((row) => row.courseId.equals(courseId));
    }
    query.orderBy([(row) => OrderingTerm.desc(row.updatedAt)]);
    return query.get();
  }

  Future<void> saveChatSessions(List<CachedChatSessionsCompanion> rows) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(cachedChatSessions, rows);
    });
  }

  Future<void> replaceChatSessionsForUser(
    String userId,
    List<CachedChatSessionsCompanion> rows, {
    String? courseId,
  }) async {
    if (rows.any(
      (row) =>
          !row.userId.present ||
          row.userId.value != userId ||
          (courseId != null &&
              (!row.courseId.present || row.courseId.value != courseId)),
    )) {
      throw ArgumentError.value(
        rows,
        'rows',
        'Every cached chat session must match the requested user and course.',
      );
    }
    await transaction(() async {
      final query = delete(cachedChatSessions)
        ..where((row) => row.userId.equals(userId));
      if (courseId != null) {
        query.where((row) => row.courseId.equals(courseId));
      }
      await query.go();
      await batch((batch) {
        batch.insertAllOnConflictUpdate(cachedChatSessions, rows);
      });
    });
  }

  Future<void> saveChatSession(CachedChatSessionsCompanion row) {
    return into(cachedChatSessions).insertOnConflictUpdate(row);
  }

  Future<void> deleteChatSession(String userId, String sessionId) {
    return (delete(
          cachedChatSessions,
        )..where((row) => row.userId.equals(userId) & row.id.equals(sessionId)))
        .go();
  }

  Future<Map<String, dynamic>?> progressSummaryForUser(String userId) async {
    final row = await (select(
      cachedProgressSummaries,
    )..where((summary) => summary.userId.equals(userId))).getSingleOrNull();
    if (row == null) return null;
    final decoded = jsonDecode(row.summaryJson);
    if (decoded is! Map) {
      throw const FormatException('Cached progress summary must be an object.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> saveProgressSummary(
    String userId,
    Map<String, dynamic> summary,
  ) {
    return into(cachedProgressSummaries).insertOnConflictUpdate(
      CachedProgressSummariesCompanion.insert(
        userId: userId,
        summaryJson: jsonEncode(summary),
        cachedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> deleteProgressSummary(String userId) {
    return (delete(
      cachedProgressSummaries,
    )..where((row) => row.userId.equals(userId))).go();
  }

  Future<void> clearUserCache(String userId) async {
    await transaction(() async {
      await (delete(
        cachedChatSessions,
      )..where((row) => row.userId.equals(userId))).go();
      await (delete(
        cachedDocuments,
      )..where((row) => row.userId.equals(userId))).go();
      await (delete(
        cachedCourses,
      )..where((row) => row.userId.equals(userId))).go();
      await (delete(
        cachedProgressSummaries,
      )..where((row) => row.userId.equals(userId))).go();
    });
  }

  Future<void> clearUserData(String userId) => clearUserCache(userId);

  Future<void> clearAllCache() async {
    await transaction(() async {
      await delete(cachedChatSessions).go();
      await delete(cachedDocuments).go();
      await delete(cachedCourses).go();
      await delete(cachedProgressSummaries).go();
    });
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(
    driftDatabase(
      name: 'smart_study_cache',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );
  ref.onDispose(database.close);
  return database;
});
