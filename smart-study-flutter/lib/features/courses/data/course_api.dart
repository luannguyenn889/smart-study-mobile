import 'package:dio/dio.dart';

import 'course_model.dart';

class CourseApi {
  const CourseApi(this._dio);

  final Dio _dio;

  Future<List<CourseModel>> list() async {
    final response = await _dio.get<List<dynamic>>('/courses');
    return response.data!
        .map((json) => CourseModel.fromJson(json as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<CourseModel> create({
    required String name,
    required String? description,
    required String? colorHex,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/courses',
      data: {
        'name': name,
        'description': description,
        'color_hex': colorHex,
      },
    );
    return CourseModel.fromJson(response.data!);
  }

  Future<CourseModel> update(
    String courseId, {
    required String name,
    required String? description,
    required String? colorHex,
  }) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/courses/$courseId',
      data: {
        'name': name,
        'description': description,
        'color_hex': colorHex,
      },
    );
    return CourseModel.fromJson(response.data!);
  }

  Future<void> delete(String courseId) async {
    await _dio.delete<void>('/courses/$courseId');
  }
}
