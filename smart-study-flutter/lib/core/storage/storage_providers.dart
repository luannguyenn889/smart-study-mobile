import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preferences_storage.dart';
import 'token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SecureTokenStorage(),
);

final preferencesStorageProvider = Provider<PreferencesStorage>(
  (ref) => SharedPreferencesStorage(),
);
