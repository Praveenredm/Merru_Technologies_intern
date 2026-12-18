import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/connectivity_service.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/theme_provider.dart';
import '../../data/datasources/local/contacts_local_datasource.dart';
import '../../data/datasources/local/database_helper.dart';
import '../../data/datasources/local/web_contacts_local_datasource.dart';
import '../../data/datasources/remote/contacts_remote_datasource.dart';
import '../../data/repositories/contacts_repository_impl.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../../domain/usecases/create_contact.dart';
import '../../domain/usecases/delete_contact.dart';
import '../../domain/usecases/get_contact_by_id.dart';
import '../../domain/usecases/get_contacts_page.dart';
import '../../domain/usecases/search_contacts.dart';
import '../../domain/usecases/sync_pending_operations.dart';
import '../../domain/usecases/update_contact.dart';

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityServiceImpl();
});

final connectivityStreamProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isConnected;
  yield* service.onConnectivityChanged;
});

final dioClientProvider = Provider<DioClient>((ref) => DioClient());

final databaseHelperProvider = Provider<DatabaseHelper>((ref) {
  final helper = DatabaseHelper();
  ref.onDispose(helper.close);
  return helper;
});

final localDataSourceProvider = Provider<ContactsLocalDataSource>((ref) {
  if (kIsWeb) {
    return WebContactsLocalDataSource(ref.watch(sharedPreferencesProvider));
  }
  return ContactsLocalDataSourceImpl(ref.watch(databaseHelperProvider));
});

final remoteDataSourceProvider = Provider<ContactsRemoteDataSource>((ref) {
  return ContactsRemoteDataSourceImpl(ref.watch(dioClientProvider));
});

final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  final repo = ContactsRepositoryImpl(
    localDataSource: ref.watch(localDataSourceProvider),
    remoteDataSource: ref.watch(remoteDataSourceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
  );
  repo.syncEngine.startAutoSync();
  ref.onDispose(repo.dispose);
  return repo;
});

final getContactsPageProvider = Provider<GetContactsPage>((ref) {
  return GetContactsPage(ref.watch(contactsRepositoryProvider));
});

final searchContactsProvider = Provider<SearchContacts>((ref) {
  return SearchContacts(ref.watch(contactsRepositoryProvider));
});

final getContactByIdProvider = Provider<GetContactById>((ref) {
  return GetContactById(ref.watch(contactsRepositoryProvider));
});

final createContactProvider = Provider<CreateContact>((ref) {
  return CreateContact(ref.watch(contactsRepositoryProvider));
});

final updateContactProvider = Provider<UpdateContact>((ref) {
  return UpdateContact(ref.watch(contactsRepositoryProvider));
});

final deleteContactProvider = Provider<DeleteContact>((ref) {
  return DeleteContact(ref.watch(contactsRepositoryProvider));
});

final syncPendingOperationsProvider = Provider<SyncPendingOperations>((ref) {
  return SyncPendingOperations(ref.watch(contactsRepositoryProvider));
});
