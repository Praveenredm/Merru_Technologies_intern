import 'package:equatable/equatable.dart';

/// Type of offline mutation queued for server synchronization.
enum SyncOperationType {
  create,
  update,
  delete;

  static SyncOperationType fromString(String value) {
    return switch (value) {
      'create' => SyncOperationType.create,
      'update' => SyncOperationType.update,
      'delete' => SyncOperationType.delete,
      _ => SyncOperationType.update,
    };
  }
}

/// Processing state of an item in the pending-sync queue.
enum SyncQueueStatus {
  pending,
  failed;

  static SyncQueueStatus fromString(String value) {
    return switch (value) {
      'failed' => SyncQueueStatus.failed,
      _ => SyncQueueStatus.pending,
    };
  }
}

/// Immutable entity representing one queued offline mutation.
class SyncOperation extends Equatable {
  const SyncOperation({
    required this.id,
    required this.contactLocalId,
    this.contactServerId,
    required this.type,
    required this.payloadJson,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    this.status = SyncQueueStatus.pending,
    required this.createdAt,
  });

  final String id;
  final String contactLocalId;
  final int? contactServerId;
  final SyncOperationType type;
  final String payloadJson;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final SyncQueueStatus status;
  final DateTime createdAt;

  SyncOperation copyWith({
    String? id,
    String? contactLocalId,
    int? contactServerId,
    SyncOperationType? type,
    String? payloadJson,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
    SyncQueueStatus? status,
    DateTime? createdAt,
  }) {
    return SyncOperation(
      id: id ?? this.id,
      contactLocalId: contactLocalId ?? this.contactLocalId,
      contactServerId: contactServerId ?? this.contactServerId,
      type: type ?? this.type,
      payloadJson: payloadJson ?? this.payloadJson,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt:
          clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        contactLocalId,
        contactServerId,
        type,
        payloadJson,
        retryCount,
        nextRetryAt,
        lastError,
        status,
        createdAt,
      ];
}
