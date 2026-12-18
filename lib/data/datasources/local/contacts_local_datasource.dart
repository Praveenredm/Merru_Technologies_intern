import 'package:sqflite/sqflite.dart';

import '../../../core/error/failures.dart';
import '../../../domain/entities/contact.dart';
import '../../../domain/entities/sync_operation.dart';
import '../../models/contact_model.dart';
import '../../models/sync_operation_model.dart';
import 'database_helper.dart';

/// Contract for local SQLite persistence of contacts and the sync queue.
abstract interface class ContactsLocalDataSource {
  Future<List<Contact>> getContacts({required int limit, required int skip});
  Future<int> getVisibleContactsCount();
  Future<List<Contact>> searchContacts(String query);
  Future<Contact?> getContactById(String localId);
  Future<void> upsertRemoteContacts(
    List<Contact> contacts, {
    bool clearSyncedBeforeInsert = false,
  });
  Future<void> upsertContact(Contact contact);
  Future<void> softDeleteContact(String localId, DateTime updatedAt);
  Future<void> hardDeleteContact(String localId);

  Future<void> enqueueOrCoalesceOperation(SyncOperation operation);
  Future<List<SyncOperation>> getPendingOperations();
  Future<List<SyncOperation>> getAllQueueOperations();
  Future<void> updateQueueOperation(SyncOperation operation);
  Future<void> removeQueueOperation(String operationId);
  Future<void> resetFailedOperations();
  Future<int> getPendingQueueCount();

  Future<void> setRemoteTotal(int total);
  Future<int?> getRemoteTotal();
}

/// SQLite-backed implementation of [ContactsLocalDataSource].
class ContactsLocalDataSourceImpl implements ContactsLocalDataSource {
  ContactsLocalDataSourceImpl(this._dbHelper);

  final DatabaseHelper _dbHelper;

  static const String _contactsTable = 'contacts';
  static const String _queueTable = 'sync_queue';
  static const String _metadataTable = 'sync_metadata';
  static const String _remoteTotalKey = 'remote_total';

  Future<Database> get _db => _dbHelper.database;

  @override
  Future<List<Contact>> getContacts({
    required int limit,
    required int skip,
  }) async {
    try {
      final db = await _db;
      final rows = await db.query(
        _contactsTable,
        where: 'is_deleted = 0',
        orderBy:
            'CASE WHEN server_id IS NULL THEN 0 ELSE 1 END ASC, server_id ASC, updated_at DESC',
        limit: limit,
        offset: skip,
      );
      return rows.map(ContactModel.fromDbMap).toList();
    } catch (e) {
      throw CacheFailure('Failed to read contacts from local database: $e');
    }
  }

  @override
  Future<int> getVisibleContactsCount() async {
    try {
      final db = await _db;
      final result = await db.rawQuery(
        'SELECT COUNT(*) as cnt FROM $_contactsTable WHERE is_deleted = 0',
      );
      return Sqflite.firstIntValue(result) ?? 0;
    } catch (e) {
      throw CacheFailure('Failed to count local contacts: $e');
    }
  }

  @override
  Future<List<Contact>> searchContacts(String query) async {
    try {
      final db = await _db;
      final trimmed = query.trim().toLowerCase();
      if (trimmed.isEmpty) {
        return await getContacts(limit: 50, skip: 0);
      }
      final pattern = '%$trimmed%';
      final rows = await db.rawQuery(
        '''
        SELECT * FROM $_contactsTable
        WHERE is_deleted = 0
          AND (
            LOWER(first_name || ' ' || last_name) LIKE ?
            OR LOWER(email) LIKE ?
            OR LOWER(phone) LIKE ?
          )
        ORDER BY CASE WHEN server_id IS NULL THEN 0 ELSE 1 END ASC, server_id ASC, updated_at DESC
        ''',
        [pattern, pattern, pattern],
      );
      return rows.map(ContactModel.fromDbMap).toList();
    } catch (e) {
      throw CacheFailure('Failed to search local contacts: $e');
    }
  }

  @override
  Future<Contact?> getContactById(String localId) async {
    try {
      final db = await _db;
      final rows = await db.query(
        _contactsTable,
        where: 'local_id = ? AND is_deleted = 0',
        whereArgs: [localId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return ContactModel.fromDbMap(rows.first);
    } catch (e) {
      throw CacheFailure('Failed to fetch contact $localId locally: $e');
    }
  }

  @override
  Future<void> upsertRemoteContacts(
    List<Contact> contacts, {
    bool clearSyncedBeforeInsert = false,
  }) async {
    try {
      final db = await _db;
      await db.transaction((txn) async {
        if (clearSyncedBeforeInsert) {
          // Preserve locally created, edited, failed, or tombstoned rows.
          await txn.delete(
            _contactsTable,
            where: "sync_status = 'synced' AND is_deleted = 0",
          );
        }

        for (final contact in contacts) {
          final existing = await txn.query(
            _contactsTable,
            columns: ['local_id', 'sync_status', 'is_deleted'],
            where: 'local_id = ?',
            whereArgs: [contact.localId],
            limit: 1,
          );

          if (existing.isNotEmpty) {
            final status = existing.first['sync_status'] as String?;
            final isDeleted = (existing.first['is_deleted'] as int? ?? 0) == 1;
            // Do not overwrite un-synced local mutations or tombstones.
            if (status != SyncStatus.synced.name || isDeleted) {
              continue;
            }
          }

          await txn.insert(
            _contactsTable,
            ContactModel.toDbMap(contact),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
    } catch (e) {
      throw CacheFailure('Failed to cache remote contacts: $e');
    }
  }

  @override
  Future<void> upsertContact(Contact contact) async {
    try {
      final db = await _db;
      await db.insert(
        _contactsTable,
        ContactModel.toDbMap(contact),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      throw CacheFailure('Failed to save contact locally: $e');
    }
  }

  @override
  Future<void> softDeleteContact(String localId, DateTime updatedAt) async {
    try {
      final db = await _db;
      await db.update(
        _contactsTable,
        <String, dynamic>{
          'is_deleted': 1,
          'sync_status': SyncStatus.pending.name,
          'sync_error': null,
          'updated_at': updatedAt.toUtc().toIso8601String(),
        },
        where: 'local_id = ?',
        whereArgs: [localId],
      );
    } catch (e) {
      throw CacheFailure('Failed to delete contact locally: $e');
    }
  }

  @override
  Future<void> hardDeleteContact(String localId) async {
    try {
      final db = await _db;
      await db.delete(
        _contactsTable,
        where: 'local_id = ?',
        whereArgs: [localId],
      );
    } catch (e) {
      throw CacheFailure('Failed to purge contact locally: $e');
    }
  }

  @override
  Future<void> enqueueOrCoalesceOperation(SyncOperation operation) async {
    try {
      final db = await _db;
      await db.transaction((txn) async {
        final existingRows = await txn.query(
          _queueTable,
          where: 'contact_local_id = ?',
          whereArgs: [operation.contactLocalId],
          orderBy: 'created_at ASC',
        );
        final existingOps =
            existingRows.map(SyncOperationModel.fromDbMap).toList();

        switch (operation.type) {
          case SyncOperationType.create:
            await txn.insert(
              _queueTable,
              SyncOperationModel.toDbMap(operation),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );

          case SyncOperationType.update:
            final createOp = existingOps
                .where((o) => o.type == SyncOperationType.create)
                .firstOrNull;
            if (createOp != null) {
              // Coalesce create + update into a single create with latest data.
              final merged = createOp.copyWith(
                payloadJson: operation.payloadJson,
                retryCount: 0,
                status: SyncQueueStatus.pending,
                clearNextRetryAt: true,
                clearLastError: true,
              );
              await txn.update(
                _queueTable,
                SyncOperationModel.toDbMap(merged),
                where: 'id = ?',
                whereArgs: [createOp.id],
              );
              return;
            }

            final updateOp = existingOps
                .where((o) => o.type == SyncOperationType.update)
                .firstOrNull;
            if (updateOp != null) {
              // Coalesce multiple offline updates into the latest payload.
              final merged = updateOp.copyWith(
                payloadJson: operation.payloadJson,
                retryCount: 0,
                status: SyncQueueStatus.pending,
                clearNextRetryAt: true,
                clearLastError: true,
              );
              await txn.update(
                _queueTable,
                SyncOperationModel.toDbMap(merged),
                where: 'id = ?',
                whereArgs: [updateOp.id],
              );
              return;
            }

            await txn.insert(
              _queueTable,
              SyncOperationModel.toDbMap(operation),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );

          case SyncOperationType.delete:
            final hasUnsyncedCreate = existingOps.any(
              (o) => o.type == SyncOperationType.create,
            );
            if (hasUnsyncedCreate) {
              // Contact never reached the server: cancel queued ops & purge.
              await txn.delete(
                _queueTable,
                where: 'contact_local_id = ?',
                whereArgs: [operation.contactLocalId],
              );
              await txn.delete(
                _contactsTable,
                where: 'local_id = ?',
                whereArgs: [operation.contactLocalId],
              );
              return;
            }

            // Remove any pending/failed updates before queuing delete.
            await txn.delete(
              _queueTable,
              where: 'contact_local_id = ? AND operation_type = ?',
              whereArgs: [
                operation.contactLocalId,
                SyncOperationType.update.name,
              ],
            );

            final hasDelete = existingOps.any(
              (o) => o.type == SyncOperationType.delete,
            );
            if (!hasDelete) {
              await txn.insert(
                _queueTable,
                SyncOperationModel.toDbMap(operation),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
        }
      });
    } catch (e) {
      throw CacheFailure('Failed to enqueue sync operation: $e');
    }
  }

  @override
  Future<List<SyncOperation>> getPendingOperations() async {
    try {
      final db = await _db;
      final rows = await db.query(
        _queueTable,
        where: 'status = ?',
        whereArgs: [SyncQueueStatus.pending.name],
        orderBy: 'created_at ASC',
      );
      return rows.map(SyncOperationModel.fromDbMap).toList();
    } catch (e) {
      throw CacheFailure('Failed to read pending sync queue: $e');
    }
  }

  @override
  Future<List<SyncOperation>> getAllQueueOperations() async {
    try {
      final db = await _db;
      final rows = await db.query(
        _queueTable,
        orderBy: 'created_at ASC',
      );
      return rows.map(SyncOperationModel.fromDbMap).toList();
    } catch (e) {
      throw CacheFailure('Failed to read sync queue: $e');
    }
  }

  @override
  Future<void> updateQueueOperation(SyncOperation operation) async {
    try {
      final db = await _db;
      await db.update(
        _queueTable,
        SyncOperationModel.toDbMap(operation),
        where: 'id = ?',
        whereArgs: [operation.id],
      );
    } catch (e) {
      throw CacheFailure('Failed to update sync operation: $e');
    }
  }

  @override
  Future<void> removeQueueOperation(String operationId) async {
    try {
      final db = await _db;
      await db.delete(
        _queueTable,
        where: 'id = ?',
        whereArgs: [operationId],
      );
    } catch (e) {
      throw CacheFailure('Failed to remove sync operation: $e');
    }
  }

  @override
  Future<void> resetFailedOperations() async {
    try {
      final db = await _db;
      await db.transaction((txn) async {
        await txn.update(
          _queueTable,
          <String, dynamic>{
            'status': SyncQueueStatus.pending.name,
            'retry_count': 0,
            'next_retry_at': null,
            'last_error': null,
          },
          where: 'status = ?',
          whereArgs: [SyncQueueStatus.failed.name],
        );

        await txn.update(
          _contactsTable,
          <String, dynamic>{
            'sync_status': SyncStatus.pending.name,
            'sync_error': null,
          },
          where: 'sync_status = ?',
          whereArgs: [SyncStatus.failed.name],
        );
      });
    } catch (e) {
      throw CacheFailure('Failed to reset failed sync operations: $e');
    }
  }

  @override
  Future<int> getPendingQueueCount() async {
    try {
      final db = await _db;
      final result = await db.rawQuery(
        'SELECT COUNT(*) as cnt FROM $_queueTable',
      );
      return Sqflite.firstIntValue(result) ?? 0;
    } catch (e) {
      throw CacheFailure('Failed to count sync queue: $e');
    }
  }

  @override
  Future<void> setRemoteTotal(int total) async {
    try {
      final db = await _db;
      await db.insert(
        _metadataTable,
        <String, dynamic>{'key': _remoteTotalKey, 'value': total.toString()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      throw CacheFailure('Failed to persist remote total: $e');
    }
  }

  @override
  Future<int?> getRemoteTotal() async {
    try {
      final db = await _db;
      final rows = await db.query(
        _metadataTable,
        where: 'key = ?',
        whereArgs: [_remoteTotalKey],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return int.tryParse(rows.first['value'] as String? ?? '');
    } catch (e) {
      throw CacheFailure('Failed to read remote total: $e');
    }
  }
}
