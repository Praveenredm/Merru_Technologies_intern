import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../domain/entities/contact.dart';
import '../../../domain/entities/sync_operation.dart';
import '../../models/contact_model.dart';
import '../../models/sync_operation_model.dart';
import 'contacts_local_datasource.dart';

/// Web fallback implementation of [ContactsLocalDataSource] backed by
/// [SharedPreferences] (browser localStorage), preserving full offline-first,
/// sync queue, and conflict-coalescing semantics on Flutter Web.
class WebContactsLocalDataSource implements ContactsLocalDataSource {
  WebContactsLocalDataSource(this._prefs);

  final SharedPreferences? _prefs;

  static const String _contactsKey = 'web_contacts_store_v1';
  static const String _queueKey = 'web_sync_queue_v1';
  static const String _remoteTotalKey = 'web_remote_total_v1';

  final Map<String, Contact> _contacts = {};
  final List<SyncOperation> _queue = [];
  int? _remoteTotal;
  bool _loaded = false;

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;

    final rawContacts = _prefs?.getString(_contactsKey);
    if (rawContacts != null && rawContacts.isNotEmpty) {
      final decoded = jsonDecode(rawContacts);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final contact = ContactModel.fromDbMap(item);
            _contacts[contact.localId] = contact;
          }
        }
      }
    }

    final rawQueue = _prefs?.getString(_queueKey);
    if (rawQueue != null && rawQueue.isNotEmpty) {
      final decoded = jsonDecode(rawQueue);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _queue.add(SyncOperationModel.fromDbMap(item));
          }
        }
      }
    }

    _remoteTotal = _prefs?.getInt(_remoteTotalKey);
  }

  Future<void> _persistContacts() async {
    final encoded = jsonEncode(
      _contacts.values.map(ContactModel.toDbMap).toList(),
    );
    await _prefs?.setString(_contactsKey, encoded);
  }

  Future<void> _persistQueue() async {
    final encoded = jsonEncode(
      _queue.map(SyncOperationModel.toDbMap).toList(),
    );
    await _prefs?.setString(_queueKey, encoded);
  }

  List<Contact> _sortedVisibleContacts() {
    final visible = _contacts.values.where((c) => !c.isDeleted).toList();
    visible.sort((a, b) {
      final aHasServer = a.serverId != null ? 1 : 0;
      final bHasServer = b.serverId != null ? 1 : 0;
      if (aHasServer != bHasServer) return aHasServer.compareTo(bHasServer);
      if (a.serverId != null && b.serverId != null) {
        final cmp = a.serverId!.compareTo(b.serverId!);
        if (cmp != 0) return cmp;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return visible;
  }

  @override
  Future<List<Contact>> getContacts({
    required int limit,
    required int skip,
  }) async {
    _ensureLoaded();
    final visible = _sortedVisibleContacts();
    if (skip >= visible.length) return [];
    final end = (skip + limit).clamp(0, visible.length);
    return visible.sublist(skip, end);
  }

  @override
  Future<int> getVisibleContactsCount() async {
    _ensureLoaded();
    return _contacts.values.where((c) => !c.isDeleted).length;
  }

  @override
  Future<List<Contact>> searchContacts(String query) async {
    _ensureLoaded();
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return getContacts(limit: 50, skip: 0);
    }
    return _sortedVisibleContacts().where((c) {
      return c.fullName.toLowerCase().contains(trimmed) ||
          c.email.toLowerCase().contains(trimmed) ||
          c.phone.toLowerCase().contains(trimmed);
    }).toList();
  }

  @override
  Future<Contact?> getContactById(String localId) async {
    _ensureLoaded();
    final contact = _contacts[localId];
    if (contact == null || contact.isDeleted) return null;
    return contact;
  }

  @override
  Future<void> upsertRemoteContacts(
    List<Contact> contacts, {
    bool clearSyncedBeforeInsert = false,
  }) async {
    _ensureLoaded();
    if (clearSyncedBeforeInsert) {
      _contacts.removeWhere(
        (_, c) => c.syncStatus == SyncStatus.synced && !c.isDeleted,
      );
    }
    for (final contact in contacts) {
      final existing = _contacts[contact.localId];
      if (existing != null &&
          (existing.syncStatus != SyncStatus.synced || existing.isDeleted)) {
        continue;
      }
      _contacts[contact.localId] = contact;
    }
    await _persistContacts();
  }

  @override
  Future<void> upsertContact(Contact contact) async {
    _ensureLoaded();
    _contacts[contact.localId] = contact;
    await _persistContacts();
  }

  @override
  Future<void> softDeleteContact(String localId, DateTime updatedAt) async {
    _ensureLoaded();
    final existing = _contacts[localId];
    if (existing != null) {
      _contacts[localId] = existing.copyWith(
        isDeleted: true,
        syncStatus: SyncStatus.pending,
        clearSyncError: true,
        updatedAt: updatedAt.toUtc(),
      );
      await _persistContacts();
    }
  }

  @override
  Future<void> hardDeleteContact(String localId) async {
    _ensureLoaded();
    _contacts.remove(localId);
    await _persistContacts();
  }

  @override
  Future<void> enqueueOrCoalesceOperation(SyncOperation operation) async {
    _ensureLoaded();
    final existingOps = _queue
        .where((o) => o.contactLocalId == operation.contactLocalId)
        .toList();

    switch (operation.type) {
      case SyncOperationType.create:
        _queue.removeWhere((o) => o.id == operation.id);
        _queue.add(operation);

      case SyncOperationType.update:
        final createIdx = _queue.indexWhere(
          (o) =>
              o.contactLocalId == operation.contactLocalId &&
              o.type == SyncOperationType.create,
        );
        if (createIdx != -1) {
          _queue[createIdx] = _queue[createIdx].copyWith(
            payloadJson: operation.payloadJson,
            retryCount: 0,
            status: SyncQueueStatus.pending,
            clearNextRetryAt: true,
            clearLastError: true,
          );
          await _persistQueue();
          return;
        }

        final updateIdx = _queue.indexWhere(
          (o) =>
              o.contactLocalId == operation.contactLocalId &&
              o.type == SyncOperationType.update,
        );
        if (updateIdx != -1) {
          _queue[updateIdx] = _queue[updateIdx].copyWith(
            payloadJson: operation.payloadJson,
            retryCount: 0,
            status: SyncQueueStatus.pending,
            clearNextRetryAt: true,
            clearLastError: true,
          );
          await _persistQueue();
          return;
        }

        _queue.add(operation);

      case SyncOperationType.delete:
        final hasUnsyncedCreate = existingOps.any(
          (o) => o.type == SyncOperationType.create,
        );
        if (hasUnsyncedCreate) {
          _queue.removeWhere(
            (o) => o.contactLocalId == operation.contactLocalId,
          );
          _contacts.remove(operation.contactLocalId);
          await _persistContacts();
          await _persistQueue();
          return;
        }

        _queue.removeWhere(
          (o) =>
              o.contactLocalId == operation.contactLocalId &&
              o.type == SyncOperationType.update,
        );
        final hasDelete = _queue.any(
          (o) =>
              o.contactLocalId == operation.contactLocalId &&
              o.type == SyncOperationType.delete,
        );
        if (!hasDelete) {
          _queue.add(operation);
        }
    }

    await _persistQueue();
  }

  @override
  Future<List<SyncOperation>> getPendingOperations() async {
    _ensureLoaded();
    return _queue
        .where((o) => o.status == SyncQueueStatus.pending)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<List<SyncOperation>> getAllQueueOperations() async {
    _ensureLoaded();
    return List<SyncOperation>.from(_queue)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<void> updateQueueOperation(SyncOperation operation) async {
    _ensureLoaded();
    final idx = _queue.indexWhere((o) => o.id == operation.id);
    if (idx != -1) {
      _queue[idx] = operation;
      await _persistQueue();
    }
  }

  @override
  Future<void> removeQueueOperation(String operationId) async {
    _ensureLoaded();
    _queue.removeWhere((o) => o.id == operationId);
    await _persistQueue();
  }

  @override
  Future<void> resetFailedOperations() async {
    _ensureLoaded();
    for (var i = 0; i < _queue.length; i++) {
      if (_queue[i].status == SyncQueueStatus.failed) {
        _queue[i] = _queue[i].copyWith(
          status: SyncQueueStatus.pending,
          retryCount: 0,
          clearNextRetryAt: true,
          clearLastError: true,
        );
      }
    }
    for (final entry in _contacts.entries) {
      if (entry.value.syncStatus == SyncStatus.failed) {
        _contacts[entry.key] = entry.value.copyWith(
          syncStatus: SyncStatus.pending,
          clearSyncError: true,
        );
      }
    }
    await _persistQueue();
    await _persistContacts();
  }

  @override
  Future<int> getPendingQueueCount() async {
    _ensureLoaded();
    return _queue.length;
  }

  @override
  Future<void> setRemoteTotal(int total) async {
    _ensureLoaded();
    _remoteTotal = total;
    await _prefs?.setInt(_remoteTotalKey, total);
  }

  @override
  Future<int?> getRemoteTotal() async {
    _ensureLoaded();
    return _remoteTotal;
  }
}
