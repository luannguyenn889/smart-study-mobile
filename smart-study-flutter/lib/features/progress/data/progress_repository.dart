import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/common/app_error.dart';
import '../../../core/common/result.dart';
import '../../../core/network/network_providers.dart';
import 'progress_api.dart';
import 'progress_models.dart';

/// Hợp đồng dữ liệu cho tính năng Tiến độ học tập (TV2).
abstract interface class ProgressRepository {
  Future<ProgressSummaryModel?> readCached(String userId);
  Future<Result<ProgressSummaryModel>> refresh(String userId);
}

/// Triển khai gọi `GET /api/v1/progress/summary` kết hợp cache phân vùng theo `userId`.
class ProgressRepositoryImpl implements ProgressRepository {
  const ProgressRepositoryImpl({required this.api});

  final ProgressApi api;

  static String _cacheKey(String userId) => 'progress_summary_v1_$userId';

  @override
  Future<ProgressSummaryModel?> readCached(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ProgressSummaryModel.fromJson(decoded);
      }
    } catch (_) {
      // Bỏ qua lỗi đọc cache cục bộ để không chặn luồng chính.
    }
    return null;
  }

  @override
  Future<Result<ProgressSummaryModel>> refresh(String userId) async {
    try {
      final summary = await api.getSummary();
      await _saveCache(userId, summary);
      return Success<ProgressSummaryModel>(summary);
    } on DioException catch (error) {
      return Failure<ProgressSummaryModel>(AppError.fromDioException(error));
    } catch (_) {
      return const Failure<ProgressSummaryModel>(
        UnknownError(message: 'Không thể tải dữ liệu tiến độ học tập.'),
      );
    }
  }

  Future<void> _saveCache(String userId, ProgressSummaryModel summary) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey(userId), jsonEncode(summary.toJson()));
    } catch (_) {}
  }
}

final progressApiProvider = Provider<ProgressApi>(
  (ref) => ProgressApi(ref.watch(dioProvider)),
);

final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => ProgressRepositoryImpl(api: ref.watch(progressApiProvider)),
);
