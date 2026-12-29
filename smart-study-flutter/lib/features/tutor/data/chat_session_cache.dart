import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import 'models/chat_models.dart';

/// Cache danh sách phiên hỏi đáp AI cục bộ, phân vùng nghiêm ngặt theo `userId`.
abstract interface class ChatSessionCache {
  Future<List<ChatSessionModel>> readSessions(
    String userId, {
    String? courseId,
  });

  Future<void> saveSessions(String userId, List<ChatSessionModel> sessions);

  Future<void> upsertSession(String userId, ChatSessionModel session);

  Future<void> removeSession(String userId, String sessionId);

  Future<Set<String>> readPinnedSessionIds(String userId);

  Future<bool> togglePinnedSession(String userId, String sessionId);

  Future<void> clearUserData(String userId);

  Future<void> clearAllData();
}

/// Triển khai chính thức nối bảng `CachedChatSessions` trong `AppDatabase` (Drift DAO của TV3).
/// Trạng thái ghim (pin) được lưu bổ sung theo `userId` qua `SharedPreferences` và dọn sạch khi đăng xuất.
class DriftChatSessionCache implements ChatSessionCache {
  const DriftChatSessionCache(this._database);

  final AppDatabase _database;

  static const String _pinnedPrefix = 'smart_study_chat_pinned_v1_';

  String _pinnedKeyFor(String userId) => '$_pinnedPrefix$userId';

  CachedChatSessionsCompanion _toCompanion(
    String userId,
    ChatSessionModel session,
  ) {
    return CachedChatSessionsCompanion.insert(
      id: session.id,
      userId: userId,
      courseId: Value<String?>(session.courseId),
      title: session.title,
      createdAt: session.createdAt.toUtc().millisecondsSinceEpoch,
      updatedAt: session.updatedAt.toUtc().millisecondsSinceEpoch,
    );
  }

  ChatSessionModel _fromRow(CachedChatSession row, Set<String> pinnedIds) {
    return ChatSessionModel(
      id: row.id,
      courseId: row.courseId,
      title: row.title,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row.createdAt,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row.updatedAt,
        isUtc: true,
      ),
      isPinned: pinnedIds.contains(row.id),
    );
  }

  Future<Set<String>> _safeReadPinned(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_pinnedKeyFor(userId));
      return list == null ? const <String>{} : Set<String>.unmodifiable(list);
    } catch (_) {
      return const <String>{};
    }
  }

  @override
  Future<List<ChatSessionModel>> readSessions(
    String userId, {
    String? courseId,
  }) async {
    if (userId.isEmpty) return const <ChatSessionModel>[];
    final rows = await _database.chatSessionsForUser(
      userId,
      courseId: courseId,
    );
    final pinnedIds = await _safeReadPinned(userId);
    final sessions = rows
        .map((row) => _fromRow(row, pinnedIds))
        .toList(growable: false);
    sessions.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return List<ChatSessionModel>.unmodifiable(sessions);
  }

  @override
  Future<void> saveSessions(
    String userId,
    List<ChatSessionModel> sessions,
  ) async {
    if (userId.isEmpty) return;
    final companions = sessions
        .map((s) => _toCompanion(userId, s))
        .toList(growable: false);
    await _database.replaceChatSessionsForUser(userId, companions);
  }

  @override
  Future<void> upsertSession(String userId, ChatSessionModel session) async {
    if (userId.isEmpty) return;
    await _database.saveChatSession(_toCompanion(userId, session));
  }

  @override
  Future<void> removeSession(String userId, String sessionId) async {
    if (userId.isEmpty) return;
    await _database.deleteChatSession(userId, sessionId);
    try {
      final pinned = Set<String>.from(await _safeReadPinned(userId));
      if (pinned.remove(sessionId)) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(_pinnedKeyFor(userId), pinned.toList());
      }
    } catch (_) {
      // Ignore SharedPreferences failure in pure unit tests without binding.
    }
  }

  @override
  Future<Set<String>> readPinnedSessionIds(String userId) async {
    if (userId.isEmpty) return const <String>{};
    return _safeReadPinned(userId);
  }

  @override
  Future<bool> togglePinnedSession(String userId, String sessionId) async {
    if (userId.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final pinned = Set<String>.from(await _safeReadPinned(userId));
    final nowPinned = pinned.add(sessionId);
    if (!nowPinned) {
      pinned.remove(sessionId);
    }
    await prefs.setStringList(_pinnedKeyFor(userId), pinned.toList());
    return nowPinned;
  }

  @override
  Future<void> clearUserData(String userId) async {
    if (userId.isEmpty) return;
    await _database.replaceChatSessionsForUser(
      userId,
      const <CachedChatSessionsCompanion>[],
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pinnedKeyFor(userId));
    } catch (_) {
      // Ignore SharedPreferences failure if unavailable.
    }
  }

  @override
  Future<void> clearAllData() async {
    await _database.delete(_database.cachedChatSessions).go();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((key) => key.startsWith(_pinnedPrefix))
          .toList(growable: false);
      await Future.wait<bool>(keys.map(prefs.remove));
    } catch (_) {
      // Ignore SharedPreferences failure if unavailable.
    }
  }
}

/// Bản cache dự phòng qua `SharedPreferences` (giữ lại cho tương thích ngược trong test).
class SharedPrefsChatSessionCache implements ChatSessionCache {
  const SharedPrefsChatSessionCache();

  static const String _keyPrefix = 'smart_study_chat_sessions_v1_';
  static const String _pinnedPrefix = 'smart_study_chat_pinned_v1_';

  String _keyFor(String userId) => '$_keyPrefix$userId';
  String _pinnedKeyFor(String userId) => '$_pinnedPrefix$userId';

  @override
  Future<List<ChatSessionModel>> readSessions(
    String userId, {
    String? courseId,
  }) async {
    if (userId.isEmpty) return const [];
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyFor(userId));
    if (raw == null || raw.isEmpty) return const [];

    try {
      final pinnedIds = await readPinnedSessionIds(userId);
      final decoded = jsonDecode(raw) as List<dynamic>;
      final sessions = decoded
          .map(
            (item) => ChatSessionModel.fromJson(item as Map<String, dynamic>),
          )
          .map(
            (s) => s.copyWith(isPinned: pinnedIds.contains(s.id) || s.isPinned),
          )
          .where((s) => courseId == null || s.courseId == courseId)
          .toList(growable: false);
      sessions.sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
      return List<ChatSessionModel>.unmodifiable(sessions);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveSessions(
    String userId,
    List<ChatSessionModel> sessions,
  ) async {
    if (userId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final sorted = List<ChatSessionModel>.from(sessions)
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final encoded = jsonEncode(
      sorted.map((s) => s.toJson()).toList(growable: false),
    );
    await prefs.setString(_keyFor(userId), encoded);
  }

  @override
  Future<void> upsertSession(String userId, ChatSessionModel session) async {
    if (userId.isEmpty) return;
    final current = List<ChatSessionModel>.from(await readSessions(userId));
    final index = current.indexWhere((s) => s.id == session.id);
    if (index == -1) {
      current.insert(0, session);
    } else {
      current[index] = session.copyWith(
        isPinned: current[index].isPinned || session.isPinned,
      );
    }
    await saveSessions(userId, current);
  }

  @override
  Future<void> removeSession(String userId, String sessionId) async {
    if (userId.isEmpty) return;
    final current = List<ChatSessionModel>.from(await readSessions(userId))
      ..removeWhere((s) => s.id == sessionId);
    await saveSessions(userId, current);
    final pinned = Set<String>.from(await readPinnedSessionIds(userId));
    if (pinned.remove(sessionId)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_pinnedKeyFor(userId), pinned.toList());
    }
  }

  @override
  Future<Set<String>> readPinnedSessionIds(String userId) async {
    if (userId.isEmpty) return const <String>{};
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_pinnedKeyFor(userId));
    return list == null ? const <String>{} : Set<String>.unmodifiable(list);
  }

  @override
  Future<bool> togglePinnedSession(String userId, String sessionId) async {
    if (userId.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final pinned = Set<String>.from(await readPinnedSessionIds(userId));
    final nowPinned = pinned.add(sessionId);
    if (!nowPinned) {
      pinned.remove(sessionId);
    }
    await prefs.setStringList(_pinnedKeyFor(userId), pinned.toList());
    return nowPinned;
  }

  @override
  Future<void> clearUserData(String userId) async {
    if (userId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyFor(userId));
    await prefs.remove(_pinnedKeyFor(userId));
  }

  @override
  Future<void> clearAllData() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where(
          (key) => key.startsWith(_keyPrefix) || key.startsWith(_pinnedPrefix),
        )
        .toList(growable: false);
    await Future.wait<bool>(keys.map(prefs.remove));
  }
}

final chatSessionCacheProvider = Provider<ChatSessionCache>(
  (ref) => DriftChatSessionCache(ref.watch(appDatabaseProvider)),
);
