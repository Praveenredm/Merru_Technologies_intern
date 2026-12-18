import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../core/error/failures.dart';
import '../../core/network/connectivity_service.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_operation.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../datasources/local/contacts_local_datasource.dart';
import '../datasources/remote/contacts_remote_datasource.dart';

/// Processes the local pending-sync queue with exponential backoff and
/// automatic connectivity-restoration triggers.
class SyncEngine {
  SyncEngine({
    required ContactsLocalDataSource localDataSource,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    required void Function() onDataChanged,
    this.maxRetries = 3,
    this.baseBackoff = const Duration(seconds: 2),
    DateTime Function()? nowProvider,
  })  : _local = localDataSource,
        _remote = remoteDataSource,
        _connectivity = connectivityService,
        _onDataChanged = onDataChanged,
        _now = nowProvider ?? DateTime.now;

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final void Function() _onDataChanged;
  final int maxRetries;
  final Duration baseBackoff;
  final DateTime Function() _now;

  bool _isSyncing = false;
  StreamSubscription<bool>? _connectivitySub;
  Timer? _retryTimer;

  /// Starts listening for connectivity restoration to auto-flush the queue.
  void startAutoSync() {
    _connectivitySub?.cancel();
    _connectivitySub = _connectivity.onConnectivityChanged.listen((online) {
      if (online) {
        flushQueue();
      }
    });
  }

  /// Computes exponential backoff delay for a given 1-based [attempt].
  Duration computeBackoff(int attempt) {
    final exponent = max(0, attempt - 1);
    final multiplier = pow(2, exponent).toInt();
    return Duration(
      milliseconds: baseBackoff.inMilliseconds * multiplier,
    );
  }

  /// Flushes all eligible pending operations in FIFO order.
  Future<SyncSummary> flushQueue() async {
    if (_isSyncing) {
      final remaining = await _local.getPendingQueueCount();
      return SyncSummary(
        succeededCount: 0,
        failedCount: 0,
        pendingCount: remaining,
      );
    }

    _isSyncing = true;
    _retryTimer?.cancel();

    var succeeded = 0;
    var failed = 0;
    String? lastError;

    try {
      final online = await _connectivity.isConnected;
      if (!online) {
        final pending = await _local.getPendingQueueCount();
        return SyncSummary(
          succeededCount: 0,
          failedCount: 0,
          pendingCount: pending,
        );
      }

      final operations = await _local.getPendingOperations();
      final now = _now().toUtc();
      Duration? earliestNextRetry;

      for (final op in operations) {
        if (op.nextRetryAt != null && now.isBefore(op.nextRetryAt!)) {
          final wait = op.nextRetryAt!.difference(now);
          if (earliestNextRetry == null || wait < earliestNextRetry) {
            earliestNextRetry = wait;
          }
          continue;
        }

        // Re-check connectivity between items so mid-sync drops don't burn retries.
        final stillOnline = await _connectivity.isConnected;
        if (!stillOnline) {
          break;
        }

        try {
          await _executeOperation(op);
          await _local.removeQueueOperation(op.id);
          succeeded++;
          _onDataChanged();
        } on Failure catch (failure) {
          // Network/timeout drops shouldn't immediately exhaust retries if offline.
          lastError = failure.message;
          final nextAttempt = op.retryCount + 1;

          if (nextAttempt >= maxRetries) {
            failed++;
            await _markOperationFailed(op, nextAttempt, failure.message);
          } else {
            final delay = computeBackoff(nextAttempt);
            final retryAt = _now().toUtc().add(delay);
            await _local.updateQueueOperation(
              op.copyWith(
                retryCount: nextAttempt,
                nextRetryAt: retryAt,
                lastError: failure.message,
                status: SyncQueueStatus.pending,
              ),
            );
            if (earliestNextRetry == null || delay < earliestNextRetry) {
              earliestNextRetry = delay;
            }
          }
          _onDataChanged();
        } catch (e) {
          lastError = e.toString();
          final nextAttempt = op.retryCount + 1;
          if (nextAttempt >= maxRetries) {
            failed++;
            await _markOperationFailed(op, nextAttempt, lastError);
          } else {
            final delay = computeBackoff(nextAttempt);
            final retryAt = _now().toUtc().add(delay);
            await _local.updateQueueOperation(
              op.copyWith(
                retryCount: nextAttempt,
                nextRetryAt: retryAt,
                lastError: lastError,
                status: SyncQueueStatus.pending,
              ),
            );
            if (earliestNextRetry == null || delay < earliestNextRetry) {
              earliestNextRetry = delay;
            }
          }
          _onDataChanged();
        }
      }

      if (earliestNextRetry != null && earliestNextRetry > Duration.zero) {
        _scheduleRetry(earliestNextRetry);
      }

      final remaining = await _local.getPendingQueueCount();
      return SyncSummary(
        succeededCount: succeeded,
        failedCount: failed,
        pendingCount: remaining,
        lastError: lastError,
      );
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _executeOperation(SyncOperation op) async {
    final payload = op.payloadJson.isNotEmpty
        ? jsonDecode(op.payloadJson) as Map<String, dynamic>
        : <String, dynamic>{};

    switch (op.type) {
      case SyncOperationType.create:
        final serverId = await _remote.createContact(payload);
        final localContact = await _local.getContactById(op.contactLocalId);
        if (localContact != null) {
          await _local.upsertContact(
            localContact.copyWith(
              serverId: serverId,
              syncStatus: SyncStatus.synced,
              clearSyncError: true,
              updatedAt: _now().toUtc(),
            ),
          );
        }

      case SyncOperationType.update:
        final serverId = op.contactServerId;
        if (serverId != null) {
          await _remote.updateContact(serverId, payload);
        }
        final localContact = await _local.getContactById(op.contactLocalId);
        if (localContact != null) {
          await _local.upsertContact(
            localContact.copyWith(
              syncStatus: SyncStatus.synced,
              clearSyncError: true,
              updatedAt: _now().toUtc(),
            ),
          );
        }

      case SyncOperationType.delete:
        final serverId = op.contactServerId;
        if (serverId != null) {
          await _remote.deleteContact(serverId);
        }
        await _local.hardDeleteContact(op.contactLocalId);
    }
  }

  Future<void> _markOperationFailed(
    SyncOperation op,
    int retryCount,
    String errorMessage,
  ) async {
    await _local.updateQueueOperation(
      op.copyWith(
        retryCount: retryCount,
        lastError: errorMessage,
        status: SyncQueueStatus.failed,
        clearNextRetryAt: true,
      ),
    );
    final contact = await _local.getContactById(op.contactLocalId);
    if (contact != null) {
      await _local.upsertContact(
        contact.copyWith(
          syncStatus: SyncStatus.failed,
          syncError: errorMessage,
        ),
      );
    }
  }

  void _scheduleRetry(Duration delay) {
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      flushQueue();
    });
  }

  void dispose() {
    _connectivitySub?.cancel();
    _retryTimer?.cancel();
  }
}
