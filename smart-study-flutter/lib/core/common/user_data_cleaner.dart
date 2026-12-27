import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tutor/data/chat_session_cache.dart';
import '../database/app_database.dart';
import '../storage/user_scoped_pdf_cache.dart';

/// Interface for wiping user-scoped local cache on logout or session expiry.
abstract interface class UserDataCleaner {
  Future<void> clearUserData(String userId);
  Future<void> clearAllPdfCaches();
}

/// Default no-op cleaner until the local database implementation overrides it.
class NoOpUserDataCleaner implements UserDataCleaner {
  const NoOpUserDataCleaner();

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
  Future<void> clearUserData(String userId) async {
    await Future.wait<void>([
      _database.clearUserData(userId),
      _pdfCache.clearUserCache(userId),
    ]);
  }

  @override
  Future<void> clearAllPdfCaches() => _pdfCache.clearAllCaches();
}

class CompositeUserDataCleaner implements UserDataCleaner {
  const CompositeUserDataCleaner(this._cleaners);

  final List<UserDataCleaner> _cleaners;

  @override
  Future<void> clearUserData(String userId) => Future.wait<void>(
    _cleaners.map((cleaner) => cleaner.clearUserData(userId)),
  );

  @override
  Future<void> clearAllPdfCaches() => Future.wait<void>(
    _cleaners.map((cleaner) => cleaner.clearAllPdfCaches()),
  );
}

class _ChatSessionCleanerAdapter implements UserDataCleaner {
  const _ChatSessionCleanerAdapter(this._cache);

  final ChatSessionCache _cache;

  @override
  Future<void> clearUserData(String userId) => _cache.clearUserData(userId);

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
