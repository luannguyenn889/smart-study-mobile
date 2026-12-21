import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/session_controller.dart';
import '../storage/storage_providers.dart';
import 'dio_client.dart';

/// Shared authenticated [Dio] HTTP client used by all feature API layers.
final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);

  return DioClient.createAuthenticatedDio(
    tokenStorage: tokenStorage,
    getSessionGeneration: () =>
        ref.read(sessionControllerProvider).sessionGeneration,
    onSessionExpired: () => ref
        .read(sessionControllerProvider.notifier)
        .invalidateSession(
          message: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        ),
  );
});
