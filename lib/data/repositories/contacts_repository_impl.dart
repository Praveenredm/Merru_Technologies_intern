import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../core/error/failures.dart';
import '../../core/network/connectivity_service.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/paginated_contacts.dart';
import '../../domain/entities/result.dart';
import '../../domain/entities/sync_operation.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../datasources/local/contacts_local_datasource.dart';
import '../datasources/remote/contacts_remote_datasource.dart';
import '../models/contact_model.dart';
import '../sync/sync_engine.dart';

/// Offline-first repository implementation where SQLite is the single source of truth.
class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl({
    required ContactsLocalDataSource localDataSource,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    SyncEngine? syncEngine,
    Uuid? uuid,
    DateTime Function()? nowProvider,
  })  : _local = localDataSource,
        _remote = remoteDataSource,
        _connectivity = connectivityService,
        _uuid = uuid ?? const Uuid(),
        _now = nowProvider ?? DateTime.now {
    _syncEngine = syncEngine ??
        SyncEngine(
          localDataSource: _local,
          remoteDataSource: _remote,
          connectivityService: _connectivity,
          onDataChanged: _notifyChanged,
          nowProvider: _now,
        );
  }

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final Uuid _uuid;
  final DateTime Function() _now;
  late final SyncEngine _syncEngine;

  final StreamController<void> _changesController =
      StreamController<void>.broadcast();
  CancelToken? _searchCancelToken;

  SyncEngine get syncEngine => _syncEngine;

  void _notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  @override
  Stream<void> get onContactsChanged => _changesController.stream;

  @override
  Future<Result<PaginatedContacts>> getContactsPage({
    required int limit,
    required int skip,
    bool forceRefresh = false,
  }) async {
    try {
      final online = await _connectivity.isConnected;
      String? warning;
      var isFromCache = !online;

      if (online) {
        try {
          final remotePage = await _remote.fetchContacts(
            limit: limit,
            skip: skip,
          );
          await _local.upsertRemoteContacts(
            remotePage.contacts,
            clearSyncedBeforeInsert: forceRefresh && skip == 0,
          );
          await _local.setRemoteTotal(remotePage.total);
        } on Failure catch (failure) {
          isFromCache = true;
          warning = failure.message;
          final cachedCount = await _local.getVisibleContactsCount();
          if (cachedCount == 0 && skip == 0) {
            return Err(failure);
          }
        }
      }

      // Always read from local DB as the single source of truth.
      final localContacts = await _local.getContacts(limit: limit, skip: skip);
      final localTotal = await _local.getVisibleContactsCount();
      final remoteTotal = await _local.getRemoteTotal();

      final effectiveTotal =
          online && remoteTotal != null && remoteTotal > localTotal
              ? remoteTotal
              : localTotal;
      final hasMore = online && warning == null
          ? (skip + localContacts.length) < effectiveTotal
          : (skip + localContacts.length) < localTotal;

      return Success(
        PaginatedContacts(
          contacts: localContacts,
          total: effectiveTotal,
          hasMore: hasMore,
          isFromCache: isFromCache,
          warningMessage: warning,
        ),
      );
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Unexpected error loading contacts: $e'));
    }
  }

  @override
  Future<Result<List<Contact>>> searchContacts(String query) async {
    try {
      cancelOngoingSearch();
      final trimmed = query.trim();
      final online = await _connectivity.isConnected;

      if (online && trimmed.isNotEmpty) {
        final token = CancelToken();
        _searchCancelToken = token;
        try {
          final remoteResults = await _remote.searchContacts(
            trimmed,
            cancelToken: token,
          );
          await _local.upsertRemoteContacts(remoteResults);
        } on CancelledFailure catch (e) {
          return Err(e);
        } on Failure {
          // Fall back silently to local DB search when remote fails.
        }
      }

      final localResults = await _local.searchContacts(trimmed);
      return Success(localResults);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Search failed: $e'));
    }
  }

  @override
  void cancelOngoingSearch() {
    if (_searchCancelToken != null && !_searchCancelToken!.isCancelled) {
      _searchCancelToken!.cancel('Superseded by newer search query');
    }
    _searchCancelToken = null;
  }

  @override
  Future<Result<Contact>> getContactById(String localId) async {
    try {
      final localContact = await _local.getContactById(localId);
      if (localContact == null) {
        return const Err(CacheFailure('Contact not found locally.'));
      }

      final online = await _connectivity.isConnected;
      if (online &&
          localContact.serverId != null &&
          localContact.syncStatus == SyncStatus.synced) {
        try {
          final remoteContact =
              await _remote.fetchContactById(localContact.serverId!);
          await _local.upsertRemoteContacts([remoteContact]);
          final refreshed = await _local.getContactById(localId);
          if (refreshed != null) {
            return Success(refreshed);
          }
        } on Failure {
          // Return cached contact if remote detail fetch fails.
        }
      }

      return Success(localContact);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Failed to load contact: $e'));
    }
  }

  @override
  Future<Result<Contact>> createContact(Contact contact) async {
    try {
      final now = _now().toUtc();
      final localId = contact.localId.isNotEmpty
          ? contact.localId
          : 'local_${_uuid.v4()}';
      final newContact = contact.copyWith(
        localId: localId,
        clearServerId: true,
        syncStatus: SyncStatus.pending,
        isDeleted: false,
        clearSyncError: true,
        updatedAt: now,
      );

      await _local.upsertContact(newContact);
      await _local.enqueueOrCoalesceOperation(
        SyncOperation(
          id: _uuid.v4(),
          contactLocalId: newContact.localId,
          type: SyncOperationType.create,
          payloadJson: jsonEncode(ContactModel.toRemoteJson(newContact)),
          createdAt: now,
        ),
      );
      _notifyChanged();

      if (await _connectivity.isConnected) {
        unawaited(_syncEngine.flushQueue());
      }

      return Success(newContact);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Failed to create contact: $e'));
    }
  }

  @override
  Future<Result<Contact>> updateContact(Contact contact) async {
    try {
      final now = _now().toUtc();
      final updated = contact.copyWith(
        syncStatus: SyncStatus.pending,
        clearSyncError: true,
        updatedAt: now,
      );

      await _local.upsertContact(updated);
      await _local.enqueueOrCoalesceOperation(
        SyncOperation(
          id: _uuid.v4(),
          contactLocalId: updated.localId,
          contactServerId: updated.serverId,
          type: SyncOperationType.update,
          payloadJson: jsonEncode(ContactModel.toRemoteJson(updated)),
          createdAt: now,
        ),
      );
      _notifyChanged();

      if (await _connectivity.isConnected) {
        unawaited(_syncEngine.flushQueue());
      }

      return Success(updated);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Failed to update contact: $e'));
    }
  }

  @override
  Future<Result<void>> deleteContact(String localId) async {
    try {
      final now = _now().toUtc();
      final existing = await _local.getContactById(localId);

      await _local.softDeleteContact(localId, now);
      await _local.enqueueOrCoalesceOperation(
        SyncOperation(
          id: _uuid.v4(),
          contactLocalId: localId,
          contactServerId: existing?.serverId,
          type: SyncOperationType.delete,
          payloadJson: '',
          createdAt: now,
        ),
      );
      _notifyChanged();

      if (await _connectivity.isConnected) {
        unawaited(_syncEngine.flushQueue());
      }

      return const Success(null);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Failed to delete contact: $e'));
    }
  }

  @override
  Future<Result<SyncSummary>> syncPendingOperations() async {
    try {
      final summary = await _syncEngine.flushQueue();
      return Success(summary);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Sync failed: $e'));
    }
  }

  @override
  Future<Result<SyncSummary>> retryFailedOperations() async {
    try {
      await _local.resetFailedOperations();
      _notifyChanged();
      final summary = await _syncEngine.flushQueue();
      return Success(summary);
    } on Failure catch (failure) {
      return Err(failure);
    } catch (e) {
      return Err(CacheFailure('Retry failed: $e'));
    }
  }

  @override
  Future<int> getPendingSyncCount() async {
    try {
      return await _local.getPendingQueueCount();
    } catch (_) {
      return 0;
    }
  }

  void dispose() {
    cancelOngoingSearch();
    _syncEngine.dispose();
    _changesController.close();
  }
}
