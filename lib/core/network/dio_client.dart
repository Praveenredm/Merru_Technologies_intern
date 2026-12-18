import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../error/failures.dart';

/// Pre-configured Dio HTTP client with explicit timeouts and typed error mapping.
class DioClient {
  DioClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConstants.baseUrl,
                connectTimeout: ApiConstants.connectTimeout,
                receiveTimeout: ApiConstants.receiveTimeout,
                sendTimeout: ApiConstants.sendTimeout,
                headers: const <String, dynamic>{
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            );

  final Dio _dio;

  Dio get dio => _dio;

  /// Maps a [DioException] into a domain [Failure].
  static Failure mapDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const TimeoutFailure();
      case DioExceptionType.connectionError:
        return const NetworkFailure();
      case DioExceptionType.cancel:
        return const CancelledFailure();
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        final data = error.response?.data;
        final serverMsg = data is Map<String, dynamic> && data['message'] is String
            ? data['message'] as String
            : 'Server error (${statusCode ?? 'unknown'})';
        return ServerFailure(serverMsg, statusCode: statusCode);
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
      default:
        return ServerFailure(
          error.message ?? 'Unexpected network error occurred.',
        );
    }
  }
}
