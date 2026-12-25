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

  Future<void> clearUserData(String userId);
}

/// Lưu cache `chat_sessions` tạm thời qua `SharedPreferences` (không đụng
/// `app_database.dart` của TV3), sẵn sàng thay bằng Drift DAO khi TV3 bàn giao.
class SharedPrefsChatSessionCache implements ChatSessionCache {
  const SharedPrefsChatSessionCache();

  static const String _keyPrefix = 'smart_study_chat_sessions_v1_';

  String _keyFor(String userId) => '$_keyPrefix$userId';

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
      final decoded = jsonDecode(raw) as List<dynamic>;
      final sessions = decoded
          .map((item) => ChatSessionModel.fromJson(item as Map<String, dynamic>))
          .where((s) => courseId == null || s.courseId == courseId)
          .toList(growable: false);
      sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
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
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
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
      current[index] = session;
    }
    await saveSessions(userId, current);
  }

  @override
  Future<void> clearUserData(String userId) async {
    if (userId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyFor(userId));
  }
}

final chatSessionCacheProvider = Provider<ChatSessionCache>(
  (ref) => const SharedPrefsChatSessionCache(),
);
