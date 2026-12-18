import 'package:equatable/equatable.dart';

/// Base typed failure returned across domain and data boundaries.
sealed class Failure extends Equatable {
  const Failure(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  List<Object?> get props => [message, statusCode];
}

/// Device has no internet connection or network is unreachable.
class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'No internet connection.']);
}

/// Request exceeded configured connect/receive/send timeout.
class TimeoutFailure extends Failure {
  const TimeoutFailure([super.message = 'Request timed out. Please try again.']);
}

/// Server returned a non-2xx HTTP status code or malformed payload.
class ServerFailure extends Failure {
  const ServerFailure(super.message, {super.statusCode});
}

/// Local SQLite database read/write failure.
class CacheFailure extends Failure {
  const CacheFailure([super.message = 'Failed to access local database.']);
}

/// Request was intentionally cancelled (e.g. stale search query).
class CancelledFailure extends Failure {
  const CancelledFailure([super.message = 'Request was cancelled.']);
}

/// Domain validation failure (e.g. invalid form input).
class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}
