import 'package:dio/dio.dart';

import 'document_model.dart';

class DocumentApi {
  const DocumentApi(this._dio);

  final Dio _dio;

  Future<List<DocumentModel>> list({String? courseId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/documents',
      queryParameters: {if (courseId != null) 'course_id': courseId},
    );
    return response.data!
        .map((json) => DocumentModel.fromJson(json as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<DocumentModel> upload({
    required String courseId,
    required String filename,
    required List<int> bytes,
  }) async {
    final formData = FormData.fromMap({
      'course_id': courseId,
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/documents/upload',
      data: formData,
    );
    return DocumentModel.fromJson(response.data!);
  }

  Future<Map<String, dynamic>> getStatus(String documentId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/documents/$documentId/status',
    );
    return response.data!;
  }

  Future<void> delete(String documentId) async {
    await _dio.delete<void>('/documents/$documentId');
  }

  Future<List<int>> readPdf(String documentId) async {
    final response = await _dio.get<List<int>>(
      '/documents/$documentId/file',
      options: Options(responseType: ResponseType.bytes),
    );
    return response.data!;
  }

  Future<List<int>> readPdfPage(String documentId, int page) async {
    final response = await _dio.get<List<int>>(
      '/documents/$documentId/pages/$page/pdf',
      options: Options(responseType: ResponseType.bytes),
    );
    return response.data!;
  }

  Future<String?> readChunkContent(String documentId, String chunkId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/documents/$documentId/chunks/$chunkId',
    );
    return response.data?['content'] as String?;
  }
}
