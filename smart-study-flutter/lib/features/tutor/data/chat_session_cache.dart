import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Lưu cache phiên chat hiện tại bằng `SharedPreferences`.
/// Drift DAO cho phiên chat được cung cấp từ `core/database/app_database.dart`.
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
          .map((item) => ChatSessionModel.fromJson(item as Map<String, dynamic>))
          .map((s) => s.copyWith(isPinned: pinnedIds.contains(s.id) || s.isPinned))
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
  (ref) => const SharedPrefsChatSessionCache(),
);
