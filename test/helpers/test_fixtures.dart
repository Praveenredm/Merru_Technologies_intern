import 'package:mocktail/mocktail.dart';
import 'package:offline_contacts_manager/core/network/connectivity_service.dart';
import 'package:offline_contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:offline_contacts_manager/data/datasources/local/database_helper.dart';
import 'package:offline_contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:offline_contacts_manager/domain/entities/contact.dart';
import 'package:offline_contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockContactsRemoteDataSource extends Mock
    implements ContactsRemoteDataSource {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class MockContactsRepository extends Mock implements ContactsRepository {}

/// Initializes an isolated in-memory SQLite database for unit tests.
Future<DatabaseHelper> createInMemoryDatabaseHelper() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: DatabaseHelper.onCreate,
    ),
  );
  return DatabaseHelper.withDatabase(db);
}

Future<ContactsLocalDataSourceImpl> createTestLocalDataSource() async {
  final helper = await createInMemoryDatabaseHelper();
  return ContactsLocalDataSourceImpl(helper);
}

Contact makeContact({
  String localId = 'remote_1',
  int? serverId = 1,
  String firstName = 'Ada',
  String lastName = 'Lovelace',
  String email = 'ada@example.com',
  String phone = '+1 555 010 9999',
  SyncStatus syncStatus = SyncStatus.synced,
  bool isDeleted = false,
}) {
  return Contact(
    localId: localId,
    serverId: serverId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    syncStatus: syncStatus,
    isDeleted: isDeleted,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

List<Contact> makeContactList(int count, {int startId = 1}) {
  return List.generate(count, (i) {
    final id = startId + i;
    return makeContact(
      localId: 'remote_$id',
      serverId: id,
      firstName: 'User$id',
      lastName: 'Test',
      email: 'user$id@example.com',
      phone: '+1 555 000 ${1000 + id}',
    );
  });
}
