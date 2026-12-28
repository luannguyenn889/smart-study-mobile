import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_providers.dart';
import 'flashcard_api.dart';
import 'flashcard_repository.dart';
import 'flashcard_repository_impl.dart';
import 'models/flashcard_models.dart';

/// API client cho Flashcards & Spaced Repetition (TV4).
final flashcardApiProvider = Provider<FlashcardApi>(
  (ref) => FlashcardApi(ref.watch(dioProvider)),
);

/// Repository dùng chung cho cụm Flashcards (TV4), Trang chủ Home (TV2)
/// và Luyện tập (TV1). Có thể override bằng `FakeFlashcardRepository` trong test.
final flashcardRepositoryProvider = Provider<FlashcardRepository>(
  (ref) => FlashcardRepositoryImpl(api: ref.watch(flashcardApiProvider)),
);

/// Hàm/provider bàn giao lấy danh sách thẻ đến hạn (toàn bộ hoặc lọc theo `courseId`).
/// TV2 (Home) và TV1 (Luyện tập) dùng trực tiếp provider này để đồng bộ trạng thái thẻ đến hạn.
final dueFlashcardsProvider = FutureProvider.autoDispose
    .family<List<FlashcardModel>, String?>((ref, courseId) {
      return ref
          .watch(flashcardRepositoryProvider)
          .getDueFlashcards(courseId: courseId);
    });

/// Provider tiện ích trả về số thẻ đến hạn hôm nay trên toàn tài khoản (dùng cho Home/Luyện tập).
final dueFlashcardsCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final due = await ref.watch(dueFlashcardsProvider(null).future);
  return due.length;
});
