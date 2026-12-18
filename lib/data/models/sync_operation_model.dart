import '../../domain/entities/sync_operation.dart';

/// SQLite mapper for [SyncOperation].
class SyncOperationModel {
  const SyncOperationModel._();

  static SyncOperation fromDbMap(Map<String, dynamic> map) {
    return SyncOperation(
      id: map['id'] as String,
      contactLocalId: map['contact_local_id'] as String,
      contactServerId: (map['contact_server_id'] as num?)?.toInt(),
      type: SyncOperationType.fromString(map['operation_type'] as String),
      payloadJson: map['payload_json'] as String,
      retryCount: (map['retry_count'] as int?) ?? 0,
      nextRetryAt: map['next_retry_at'] != null
          ? DateTime.tryParse(map['next_retry_at'] as String)
          : null,
      lastError: map['last_error'] as String?,
      status: SyncQueueStatus.fromString(
          (map['status'] as String?) ?? 'pending'),
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  static Map<String, dynamic> toDbMap(SyncOperation op) {
    return <String, dynamic>{
      'id': op.id,
      'contact_local_id': op.contactLocalId,
      'contact_server_id': op.contactServerId,
      'operation_type': op.type.name,
      'payload_json': op.payloadJson,
      'retry_count': op.retryCount,
      'next_retry_at': op.nextRetryAt?.toUtc().toIso8601String(),
      'last_error': op.lastError,
      'status': op.status.name,
      'created_at': op.createdAt.toUtc().toIso8601String(),
    };
  }
}
