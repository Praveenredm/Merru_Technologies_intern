import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:offline_contacts_manager/core/error/failures.dart';
import 'package:offline_contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:offline_contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:offline_contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:offline_contacts_manager/data/sync/sync_engine.dart';
import 'package:offline_contacts_manager/domain/entities/contact.dart';
import 'package:offline_contacts_manager/domain/entities/sync_operation.dart';

import '../helpers/test_fixtures.dart';

void main() {
  late ContactsLocalDataSourceImpl localDataSource;
  late MockContactsRemoteDataSource remoteDataSource;
  late MockConnectivityService connectivityService;
  late ContactsRepositoryImpl repository;

  setUp(() async {
    localDataSource = await createTestLocalDataSource();
    remoteDataSource = MockContactsRemoteDataSource();
    connectivityService = MockConnectivityService();

    when(() => connectivityService.onConnectivityChanged)
        .thenAnswer((_) => const Stream<bool>.empty());

    final syncEngine = SyncEngine(
      localDataSource: localDataSource,
      remoteDataSource: remoteDataSource,
      connectivityService: connectivityService,
      onDataChanged: () {},
      baseBackoff: Duration.zero,
    );

    repository = ContactsRepositoryImpl(
      localDataSource: localDataSource,
      remoteDataSource: remoteDataSource,
      connectivityService: connectivityService,
      syncEngine: syncEngine,
    );
  });

  tearDown(() {
    repository.dispose();
  });

  group('getContactsPage', () {
    test('fetches remote page when online and reads from local DB as truth',
        () async {
      final remoteContacts = makeContactList(3);
      when(() => connectivityService.isConnected).thenAnswer((_) async => true);
      when(() => remoteDataSource.fetchContacts(limit: 20, skip: 0))
          .thenAnswer((_) async => RemoteContactsPage(
                contacts: remoteContacts,
                total: 3,
              ));

      final result = await repository.getContactsPage(limit: 20, skip: 0);

      expect(result.isSuccess, isTrue);
      result.when(
        success: (page) {
          expect(page.contacts.length, 3);
          expect(page.contacts.first.firstName, 'User1');
          expect(page.isFromCache, isFalse);
          expect(page.hasMore, isFalse);
        },
        failure: (_) => fail('Expected success'),
      );
      verify(() => remoteDataSource.fetchContacts(limit: 20, skip: 0)).called(1);
    });

    test('returns local cached contacts when offline without calling remote',
        () async {
      await localDataSource.upsertRemoteContacts(makeContactList(2));
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      final result = await repository.getContactsPage(limit: 20, skip: 0);

      expect(result.isSuccess, isTrue);
      result.when(
        success: (page) {
          expect(page.contacts.length, 2);
          expect(page.isFromCache, isTrue);
        },
        failure: (_) => fail('Expected success'),
      );
      verifyNever(() => remoteDataSource.fetchContacts(
            limit: any(named: 'limit'),
            skip: any(named: 'skip'),
          ));
    });

    test('returns empty result cleanly when offline on first run (empty cache)',
        () async {
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      final result = await repository.getContactsPage(limit: 20, skip: 0);

      expect(result.isSuccess, isTrue);
      result.when(
        success: (page) {
          expect(page.contacts, isEmpty);
          expect(page.isFromCache, isTrue);
          expect(page.hasMore, isFalse);
        },
        failure: (_) => fail('Expected empty success'),
      );
    });

    test('returns Err when online fetch fails and local cache is empty',
        () async {
      when(() => connectivityService.isConnected).thenAnswer((_) async => true);
      when(() => remoteDataSource.fetchContacts(limit: 20, skip: 0))
          .thenThrow(const ServerFailure('Service unavailable', statusCode: 503));

      final result = await repository.getContactsPage(limit: 20, skip: 0);

      expect(result.isFailure, isTrue);
      result.when(
        success: (_) => fail('Expected failure'),
        failure: (failure) => expect(failure, isA<ServerFailure>()),
      );
    });

    test('preserves cached contacts with warning if connection drops mid-pagination',
        () async {
      await localDataSource.upsertRemoteContacts(makeContactList(5));
      when(() => connectivityService.isConnected).thenAnswer((_) async => true);
      when(() => remoteDataSource.fetchContacts(limit: 5, skip: 0))
          .thenThrow(const TimeoutFailure());

      final result = await repository.getContactsPage(limit: 5, skip: 0);

      expect(result.isSuccess, isTrue);
      result.when(
        success: (page) {
          expect(page.contacts.length, 5);
          expect(page.isFromCache, isTrue);
          expect(page.warningMessage, isNotNull);
        },
        failure: (_) => fail('Expected cached fallback'),
      );
    });
  });

  group('offline search', () {
    test('searches local SQLite by name and email when offline', () async {
      await localDataSource.upsertRemoteContacts([
        makeContact(
          localId: 'remote_1',
          serverId: 1,
          firstName: 'Grace',
          lastName: 'Hopper',
          email: 'grace@navy.mil',
        ),
        makeContact(
          localId: 'remote_2',
          serverId: 2,
          firstName: 'Alan',
          lastName: 'Turing',
          email: 'alan@bletchley.uk',
        ),
      ]);
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      final result = await repository.searchContacts('grace');

      expect(result.isSuccess, isTrue);
      result.when(
        success: (contacts) {
          expect(contacts.length, 1);
          expect(contacts.first.firstName, 'Grace');
        },
        failure: (_) => fail('Expected search results'),
      );
    });
  });

  group('offline mutations & conflict coalescing', () {
    test('create offline then edit offline coalesces into a single CREATE',
        () async {
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      final created = (await repository.createContact(
        makeContact(
          localId: '',
          serverId: null,
          firstName: 'Draft',
          lastName: 'User',
          email: 'draft@example.com',
          phone: '1234567',
        ),
      ))
          .when(success: (c) => c, failure: (_) => throw Exception());

      await repository.updateContact(
        created.copyWith(firstName: 'Final', email: 'final@example.com'),
      );

      final queue = await localDataSource.getAllQueueOperations();
      expect(queue.length, 1);
      expect(queue.first.type, SyncOperationType.create);
      expect(queue.first.payloadJson, contains('Final'));
      expect(queue.first.payloadJson, contains('final@example.com'));

      final stored = await localDataSource.getContactById(created.localId);
      expect(stored?.firstName, 'Final');
      expect(stored?.syncStatus, SyncStatus.pending);
    });

    test('create offline then delete offline cancels queue & purges locally',
        () async {
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      final created = (await repository.createContact(
        makeContact(
          localId: '',
          serverId: null,
          firstName: 'Temp',
          lastName: 'Contact',
        ),
      ))
          .when(success: (c) => c, failure: (_) => throw Exception());

      await repository.deleteContact(created.localId);

      final queue = await localDataSource.getAllQueueOperations();
      expect(queue, isEmpty);

      final stored = await localDataSource.getContactById(created.localId);
      expect(stored, isNull);
    });

    test('edit then delete on synced contact collapses UPDATE into DELETE',
        () async {
      final synced = makeContact(localId: 'remote_10', serverId: 10);
      await localDataSource.upsertContact(synced);
      when(() => connectivityService.isConnected)
          .thenAnswer((_) async => false);

      await repository.updateContact(synced.copyWith(firstName: 'Edited'));
      await repository.deleteContact(synced.localId);

      final queue = await localDataSource.getAllQueueOperations();
      expect(queue.length, 1);
      expect(queue.first.type, SyncOperationType.delete);
      expect(queue.first.contactServerId, 10);
    });
  });
}
