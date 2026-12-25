import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tutor/data/chat_session_cache.dart';
import '../database/app_database.dart';

/// Interface for wiping user-scoped local cache on logout or session expiry.
abstract interface class UserDataCleaner {
  Future<void> clearUserData(String userId);
}

/// Default no-op cleaner until the local database implementation overrides it.
class NoOpUserDataCleaner implements UserDataCleaner {
  const NoOpUserDataCleaner();

  @override
  Future<void> clearUserData(String userId) async {}
}

class DatabaseUserDataCleaner implements UserDataCleaner {
  const DatabaseUserDataCleaner(this._database);

  final AppDatabase _database;

  @override
  Future<void> clearUserData(String userId) =>
      _database.clearUserData(userId);
}

class CompositeUserDataCleaner implements UserDataCleaner {
  const CompositeUserDataCleaner(this._cleaners);

  final List<UserDataCleaner> _cleaners;

  @override
  Future<void> clearUserData(String userId) async {
    for (final cleaner in _cleaners) {
      try {
        await cleaner.clearUserData(userId);
      } catch (_) {}
    }
  }
}

class _ChatSessionCleanerAdapter implements UserDataCleaner {
  const _ChatSessionCleanerAdapter(this._cache);

  final ChatSessionCache _cache;

  @override
  Future<void> clearUserData(String userId) => _cache.clearUserData(userId);
}

final userDataCleanerProvider = Provider<UserDataCleaner>(
  (ref) => CompositeUserDataCleaner([
    DatabaseUserDataCleaner(ref.watch(appDatabaseProvider)),
    _ChatSessionCleanerAdapter(ref.watch(chatSessionCacheProvider)),
  ]),
);
