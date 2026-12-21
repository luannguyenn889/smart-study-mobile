import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final userDataCleanerProvider = Provider<UserDataCleaner>(
  (ref) => const NoOpUserDataCleaner(),
);
