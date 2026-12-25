import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/session_controller.dart';
import '../../../core/network/network_providers.dart';
import 'chat_session_cache.dart';
import 'tutor_api.dart';
import 'tutor_repository.dart';
import 'tutor_repository_impl.dart';

final tutorApiProvider = Provider<TutorApi>(
  (ref) => TutorApi(ref.watch(dioProvider)),
);

final tutorRepositoryProvider = Provider<TutorRepository>(
  (ref) => TutorRepositoryImpl(
    api: ref.watch(tutorApiProvider),
    cache: ref.watch(chatSessionCacheProvider),
    getCurrentUserId: () => ref.read(sessionControllerProvider).user?.id,
  ),
);
