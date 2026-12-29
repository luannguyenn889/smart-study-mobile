import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tutor/data/chat_session_cache.dart';
import '../database/app_database.dart';
import '../storage/user_scoped_pdf_cache.dart';

/// Interface for wiping user-scoped local cache on logout or session expiry.
abstract interface class UserDataCleaner {
  Future<void> clearUserCache(String userId);
  Future<void> clearAllCache();
  Future<void> clearUserData(String userId);
  Future<void> clearAllPdfCaches();
}

/// No-op implementation for disabled cache cleanup.
class NoOpUserDataCleaner implements UserDataCleaner {
  const NoOpUserDataCleaner();

  @override
  Future<void> clearUserCache(String userId) async {}

  @override
  Future<void> clearAllCache() async {}

  @override
  Future<void> clearUserData(String userId) async {}

  @override
  Future<void> clearAllPdfCaches() async {}
}

class DatabaseUserDataCleaner implements UserDataCleaner {
  const DatabaseUserDataCleaner(this._database, this._pdfCache);

  final AppDatabase _database;
  final UserScopedPdfCache _pdfCache;

  @override
  Future<void> clearUserCache(String userId) async {
    await Future.wait<void>([
      _database.clearUserCache(userId),
      _pdfCache.clearUserCache(userId),
    ]);
  }

  @override
  Future<void> clearAllCache() async {
    await Future.wait<void>([
      _database.clearAllCache(),
      _pdfCache.clearAllCaches(),
    ]);
  }

  @override
  Future<void> clearUserData(String userId) => clearUserCache(userId);

  @override
  Future<void> clearAllPdfCaches() => _pdfCache.clearAllCaches();
}

class CompositeUserDataCleaner implements UserDataCleaner {
  const CompositeUserDataCleaner(this._cleaners);

  final List<UserDataCleaner> _cleaners;

  @override
  Future<void> clearUserCache(String userId) => Future.wait<void>(
    _cleaners.map((cleaner) => cleaner.clearUserCache(userId)),
  );

  @override
  Future<void> clearAllCache() =>
      Future.wait<void>(_cleaners.map((cleaner) => cleaner.clearAllCache()));

  @override
  Future<void> clearUserData(String userId) => clearUserCache(userId);

  @override
  Future<void> clearAllPdfCaches() => Future.wait<void>(
    _cleaners.map((cleaner) => cleaner.clearAllPdfCaches()),
  );
}

class _ChatSessionCleanerAdapter implements UserDataCleaner {
  const _ChatSessionCleanerAdapter(this._cache);

  final ChatSessionCache _cache;

  @override
  Future<void> clearUserCache(String userId) => _cache.clearUserData(userId);

  @override
  Future<void> clearAllCache() => _cache.clearAllData();

  @override
  Future<void> clearUserData(String userId) => clearUserCache(userId);

  @override
  Future<void> clearAllPdfCaches() async {}
}

final userDataCleanerProvider = Provider<UserDataCleaner>(
  (ref) => CompositeUserDataCleaner([
    DatabaseUserDataCleaner(
      ref.watch(appDatabaseProvider),
      ref.watch(userScopedPdfCacheProvider),
    ),
    _ChatSessionCleanerAdapter(ref.watch(chatSessionCacheProvider)),
  ]),
);
