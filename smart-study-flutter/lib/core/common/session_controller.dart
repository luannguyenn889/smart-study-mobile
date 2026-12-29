import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/storage_providers.dart';
import 'app_error.dart';
import 'result.dart';
import 'session_state.dart';
import 'user_data_cleaner.dart';

/// Manages active session state, generation checks, token cleanup, and cache wipe.
class SessionController extends Notifier<SessionState> {
  int _authenticationAttempt = 0;

  @override
  SessionState build() => const SessionState.initial();

  Future<void> restoreSession(
    Future<Result<SessionUser>> Function() fetchCurrentUser,
  ) async {
    final tokenStorage = ref.read(tokenStorageProvider);
    final tokens = await tokenStorage.readTokens();
    if (tokens == null || tokens.accessToken.isEmpty) {
      if (state.status == SessionStatus.unknown) {
        await ref.read(userDataCleanerProvider).clearAllPdfCaches();
      }
      state = state.copyWith(
        status: SessionStatus.unauthenticated,
        clearUser: true,
        clearTerminationMessage: true,
      );
      return;
    }

    final generationAtStart = state.sessionGeneration;
    final result = await fetchCurrentUser();

    if (state.sessionGeneration != generationAtStart) {
      return;
    }

    switch (result) {
      case Success<SessionUser>(:final data):
        state = state.copyWith(
          status: SessionStatus.authenticated,
          user: data,
          clearTerminationMessage: true,
        );
      case Failure<SessionUser>(:final error):
        if (error is UnauthorizedError) {
          if (state.status == SessionStatus.unknown) {
            await ref.read(userDataCleanerProvider).clearAllPdfCaches();
          }
          await invalidateSession(
            message: 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
          );
        } else {
          state = state.copyWith(
            status: SessionStatus.unauthenticated,
            clearUser: true,
            terminationMessage: error.message,
          );
        }
    }
  }

  Future<void> onAuthenticated(SessionUser user) async {
    final attempt = ++_authenticationAttempt;
    final previousUserId = state.user?.id;
    if (previousUserId != null && previousUserId != user.id) {
      state = SessionState(
        status: SessionStatus.unauthenticated,
        sessionGeneration: state.sessionGeneration + 1,
      );
      await ref.read(userDataCleanerProvider).clearUserCache(previousUserId);
    }
    if (attempt != _authenticationAttempt) return;

    state = SessionState(
      status: SessionStatus.authenticated,
      user: user,
      sessionGeneration: state.sessionGeneration + 1,
      terminationMessage: null,
    );
  }

  Future<void> logout() async {
    await invalidateSession();
  }

  Future<void> invalidateSession({String? message}) async {
    _authenticationAttempt++;
    final previousUserId = state.user?.id;
    final nextGeneration = state.sessionGeneration + 1;

    state = SessionState(
      status: SessionStatus.unauthenticated,
      user: null,
      sessionGeneration: nextGeneration,
      terminationMessage: message,
    );

    final tokenStorage = ref.read(tokenStorageProvider);
    final userDataCleaner = ref.read(userDataCleanerProvider);

    try {
      await tokenStorage.clearTokens();
    } catch (_) {}

    if (previousUserId != null && previousUserId.isNotEmpty) {
      await userDataCleaner.clearUserCache(previousUserId);
    }
  }

  void clearTerminationMessage() {
    if (state.terminationMessage != null) {
      state = state.copyWith(clearTerminationMessage: true);
    }
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

/// [ChangeNotifier] adapter for `go_router`'s `refreshListenable`.
class SessionListenable extends ChangeNotifier {
  SessionListenable(Ref ref) {
    _subscription = ref.listen<SessionState>(sessionControllerProvider, (
      previous,
      next,
    ) {
      if (previous?.status != next.status ||
          previous?.user?.id != next.user?.id) {
        notifyListeners();
      }
    });
  }

  late final ProviderSubscription<SessionState> _subscription;

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }
}

final sessionListenableProvider = Provider<SessionListenable>((ref) {
  final listenable = SessionListenable(ref);
  ref.onDispose(listenable.dispose);
  return listenable;
});
