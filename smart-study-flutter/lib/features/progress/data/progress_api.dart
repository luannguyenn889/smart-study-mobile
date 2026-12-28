import 'package:dio/dio.dart';

import 'progress_models.dart';

/// Gọi API Tiến độ học tập (`GET /api/v1/progress/summary`).
class ProgressApi {
  const ProgressApi(this._dio);

  final Dio _dio;

  /// Xác định múi giờ thiết bị gửi lên backend theo SRS §7.1.
  /// Ưu tiên tên IANA phổ biến (VD: `Asia/Ho_Chi_Minh`), dự phòng offset `UTC+HH:MM`.
  static String detectDeviceTimezone([DateTime? now]) {
    final offset = (now ?? DateTime.now()).timeZoneOffset;
    if (offset == const Duration(hours: 7)) {
      return 'Asia/Ho_Chi_Minh';
    }
    if (offset == Duration.zero) {
      return 'UTC';
    }
    final sign = offset.isNegative ? '-' : '+';
    final absMinutes = offset.inMinutes.abs();
    final hours = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (absMinutes % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hours:$minutes';
  }

  Future<ProgressSummaryModel> getSummary({String? timezone}) async {
    final tz = (timezone != null && timezone.trim().isNotEmpty)
        ? timezone.trim()
        : detectDeviceTimezone();
    final response = await _dio.get<Map<String, dynamic>>(
      '/progress/summary',
      queryParameters: <String, dynamic>{'timezone': tz},
    );
    return ProgressSummaryModel.fromJson(
      response.data ?? const <String, dynamic>{},
    );
  }
}
