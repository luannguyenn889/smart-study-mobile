import 'package:dio/dio.dart';

/// Base sealed error type shared across Smart Study repositories and UI.
sealed class AppError {
  const AppError({
    required this.message,
    this.statusCode,
    this.isRetryable = false,
  });

  /// User-facing Vietnamese error message.
  final String message;

  /// Optional HTTP status code associated with the error.
  final int? statusCode;

  /// Whether retrying the same operation may succeed without user changes.
  final bool isRetryable;

  /// Maps a [DioException] into a typed [AppError] without exposing secrets.
  factory AppError.fromDioException(DioException exception) {
    final statusCode = exception.response?.statusCode;
    final serverDetail = _extractServerDetail(exception.response?.data);

    switch (exception.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const NetworkError(
          message: 'Kết nối máy chủ quá thời gian. Vui lòng thử lại.',
        );
      case DioExceptionType.connectionError:
        return const NetworkError(
          message: 'Không có kết nối mạng hoặc không thể kết nối máy chủ.',
        );
      case DioExceptionType.cancel:
        return const NetworkError(
          message: 'Yêu cầu đã bị hủy.',
          isRetryable: false,
        );
      case DioExceptionType.badCertificate:
        return const NetworkError(
          message: 'Chứng chỉ bảo mật máy chủ không hợp lệ.',
          isRetryable: false,
        );
      case DioExceptionType.badResponse:
        return _fromStatusCode(statusCode, serverDetail);
      case DioExceptionType.unknown:
        if (statusCode != null) {
          return _fromStatusCode(statusCode, serverDetail);
        }
        return const NetworkError(
          message: 'Không thể kết nối tới máy chủ. Vui lòng kiểm tra mạng.',
        );
    }
  }

  static AppError _fromStatusCode(int? statusCode, String? serverDetail) {
    switch (statusCode) {
      case 400:
      case 422:
        return ValidationError(
          message: serverDetail ?? 'Dữ liệu gửi lên không hợp lệ.',
          statusCode: statusCode,
        );
      case 401:
        return UnauthorizedError(
          message:
              serverDetail ?? 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn.',
          statusCode: 401,
        );
      case 403:
        return UnauthorizedError(
          message: serverDetail ?? 'Bạn không có quyền thực hiện thao tác này.',
          statusCode: 403,
        );
      case 404:
        return NotFoundError(
          message: serverDetail ?? 'Không tìm thấy dữ liệu yêu cầu.',
        );
      case 409:
        return ConflictError(message: serverDetail ?? 'Dữ liệu đã tồn tại.');
      case 413:
        return PayloadTooLargeError(
          message: serverDetail ?? 'Tệp vượt quá dung lượng tối đa 20 MB.',
        );
      case 503:
        return ServiceUnavailableError(
          message:
              serverDetail ??
              'Dịch vụ tạm thời không khả dụng. Vui lòng thử lại.',
        );
      default:
        if (statusCode != null && statusCode >= 500) {
          return ServiceUnavailableError(
            message: serverDetail ?? 'Máy chủ gặp sự cố. Vui lòng thử lại sau.',
            statusCode: statusCode,
          );
        }
        return UnknownError(
          message: serverDetail ?? 'Đã xảy ra lỗi không xác định.',
          statusCode: statusCode,
        );
    }
  }

  static String? _extractServerDetail(Object? data) {
    if (data is Map<String, dynamic>) {
      final detail = data['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map<String, dynamic> && first['msg'] is String) {
          return (first['msg'] as String).trim();
        }
      }
    }
    return null;
  }

  @override
  String toString() =>
      '$runtimeType(statusCode: $statusCode, message: $message)';
}

final class NetworkError extends AppError {
  const NetworkError({
    required super.message,
    super.statusCode,
    super.isRetryable = true,
  });
}

final class UnauthorizedError extends AppError {
  const UnauthorizedError({required super.message, super.statusCode = 401});
}

final class ConflictError extends AppError {
  const ConflictError({required super.message, super.statusCode = 409});
}

final class ValidationError extends AppError {
  const ValidationError({required super.message, super.statusCode = 400});
}

final class NotFoundError extends AppError {
  const NotFoundError({required super.message, super.statusCode = 404});
}

final class InvalidPdfError extends AppError {
  const InvalidPdfError({super.message = 'Tệp PDF không hợp lệ hoặc bị hỏng.'})
    : super(isRetryable: false);
}

final class SessionChangedError extends AppError {
  const SessionChangedError({
    super.message = 'Phiên đăng nhập đã thay đổi. Vui lòng mở lại tài liệu.',
  }) : super(isRetryable: false);
}

final class PayloadTooLargeError extends AppError {
  const PayloadTooLargeError({required super.message, super.statusCode = 413});
}

final class ServiceUnavailableError extends AppError {
  const ServiceUnavailableError({
    required super.message,
    super.statusCode = 503,
    super.isRetryable = true,
  });
}

final class UnknownError extends AppError {
  const UnknownError({required super.message, super.statusCode});
}
