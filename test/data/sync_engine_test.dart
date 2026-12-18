import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:offline_contacts_manager/core/error/failures.dart';
import 'package:offline_contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:offline_contacts_manager/data/sync/sync_engine.dart';
import 'package:offline_contacts_manager/domain/entities/contact.dart';
import 'package:offline_contacts_manager/domain/entities/sync_operation.dart';

import '../helpers/test_fixtures.dart';

void main() {
  late ContactsLocalDataSourceImpl localDataSource;
  late MockContactsRemoteDataSource remoteDataSource;
  late MockConnectivityService connectivityService;
  late SyncEngine syncEngine;

  setUp(() async {
    localDataSource = await createTestLocalDataSource();
    remoteDataSource = MockContactsRemoteDataSource();
    connectivityService = MockConnectivityService();

    syncEngine = SyncEngine(
      localDataSource: localDataSource,
      remoteDataSource: remoteDataSource,
      connectivityService: connectivityService,
      onDataChanged: () {},
      maxRetries: 3,
      baseBackoff: const Duration(milliseconds: 1),
    );
  });

  tearDown(() {
    syncEngine.dispose();
  });

  test('computes exponential backoff delays correctly', () {
    final engine = SyncEngine(
      localDataSource: localDataSource,
      remoteDataSource: remoteDataSource,
      connectivityService: connectivityService,
      onDataChanged: () {},
      baseBackoff: const Duration(seconds: 2),
    );

    expect(engine.computeBackoff(1), const Duration(seconds: 2));
    expect(engine.computeBackoff(2), const Duration(seconds: 4));
    expect(engine.computeBackoff(3), const Duration(seconds: 8));
    engine.dispose();
  });

  test('flushes pending create operation and marks contact as synced',
      () async {
    final contact = makeContact(
      localId: 'local_abc',
      serverId: null,
      syncStatus: SyncStatus.pending,
    );
    await localDataSource.upsertContact(contact);
    await localDataSource.enqueueOrCoalesceOperation(
      SyncOperation(
        id: 'op_1',
        contactLocalId: 'local_abc',
        type: SyncOperationType.create,
        payloadJson: jsonEncode({'firstName': 'Ada', 'lastName': 'Lovelace'}),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    when(() => connectivityService.isConnected).thenAnswer((_) async => true);
    when(() => remoteDataSource.createContact(any()))
        .thenAnswer((_) async => 209);

    final summary = await syncEngine.flushQueue();

    expect(summary.succeededCount, 1);
    expect(summary.failedCount, 0);
    expect(summary.pendingCount, 0);

    final updated = await localDataSource.getContactById('local_abc');
    expect(updated?.serverId, 209);
    expect(updated?.syncStatus, SyncStatus.synced);
  });

  test('does not execute or fail queue items when offline', () async {
    await localDataSource.enqueueOrCoalesceOperation(
      SyncOperation(
        id: 'op_offline',
        contactLocalId: 'local_1',
        type: SyncOperationType.create,
        payloadJson: jsonEncode({'firstName': 'Offline'}),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    when(() => connectivityService.isConnected).thenAnswer((_) async => false);

    final summary = await syncEngine.flushQueue();

    expect(summary.succeededCount, 0);
    expect(summary.failedCount, 0);
    expect(summary.pendingCount, 1);
    verifyNever(() => remoteDataSource.createContact(any()));
  });

  test('marks operation and contact as failed after maxRetries failures',
      () async {
    final contact = makeContact(
      localId: 'remote_5',
      serverId: 5,
      syncStatus: SyncStatus.pending,
    );
    await localDataSource.upsertContact(contact);
    await localDataSource.enqueueOrCoalesceOperation(
      SyncOperation(
        id: 'op_fail',
        contactLocalId: 'remote_5',
        contactServerId: 5,
        type: SyncOperationType.update,
        payloadJson: jsonEncode({'firstName': 'Updated'}),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    when(() => connectivityService.isConnected).thenAnswer((_) async => true);
    when(() => remoteDataSource.updateContact(5, any()))
        .thenThrow(const ServerFailure('Internal Server Error', statusCode: 500));

    // Attempt 1 & 2: remain pending with incremented retryCount
    await syncEngine.flushQueue();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await syncEngine.flushQueue();
    await Future<void>.delayed(const Duration(milliseconds: 5));

    // Attempt 3: reaches maxRetries (3) -> marked failed
    final summary = await syncEngine.flushQueue();

    expect(summary.failedCount, 1);
    final storedContact = await localDataSource.getContactById('remote_5');
    expect(storedContact?.syncStatus, SyncStatus.failed);
    expect(storedContact?.syncError, contains('Internal Server Error'));

    final queue = await localDataSource.getAllQueueOperations();
    expect(queue.single.status, SyncQueueStatus.failed);
    expect(queue.single.retryCount, 3);
  });
}
