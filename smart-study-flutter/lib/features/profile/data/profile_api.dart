import 'package:dio/dio.dart';

import 'profile_models.dart';

class ProfileApi {
  const ProfileApi(this._dio);

  final Dio _dio;

  Future<ProfileStats> getProgressSummary() async {
    final response = await _dio.get<Map<String, dynamic>>('/progress/summary');
    return ProfileStats.fromProgressJson(
      response.data ?? const <String, dynamic>{},
    );
  }
}
