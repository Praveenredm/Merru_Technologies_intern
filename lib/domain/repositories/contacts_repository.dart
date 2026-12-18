import '../entities/contact.dart';
import '../entities/paginated_contacts.dart';
import '../entities/result.dart';

/// Summary of a sync queue flush run.
class SyncSummary {
  const SyncSummary({
    required this.succeededCount,
    required this.failedCount,
    required this.pendingCount,
    this.lastError,
  });

  final int succeededCount;
  final int failedCount;
  final int pendingCount;
  final String? lastError;

  bool get hasFailures => failedCount > 0;
}

/// Abstract repository contract separating domain from data implementation.
abstract interface class ContactsRepository {
  /// Emits an event whenever local contacts or sync statuses change.
  Stream<void> get onContactsChanged;

  /// Fetches a page of contacts. Always reads from the local database as the
  /// single source of truth after attempting remote sync when online.
  Future<Result<PaginatedContacts>> getContactsPage({
    required int limit,
    required int skip,
    bool forceRefresh = false,
  });

  /// Searches contacts by name/email. Uses remote search + local cache when
  /// online, and falls back to local SQLite search when offline.
  Future<Result<List<Contact>>> searchContacts(String query);

  /// Cancels any in-flight remote search request (for stale-response prevention).
  void cancelOngoingSearch();

  /// Returns a single contact by [localId] from the local database,
  /// optionally refreshing from remote if online and synced.
  Future<Result<Contact>> getContactById(String localId);

  /// Creates a contact locally (immediate optimistic write) and enqueues a sync
  /// operation. Attempts immediate sync if online.
  Future<Result<Contact>> createContact(Contact contact);

  /// Updates a contact locally and enqueues/coalesces a sync operation.
  Future<Result<Contact>> updateContact(Contact contact);

  /// Optimistically hides/deletes a contact locally and enqueues/coalesces
  /// a delete operation in the sync queue.
  Future<Result<void>> deleteContact(String localId);

  /// Flushes pending operations in the sync queue with exponential backoff.
  Future<Result<SyncSummary>> syncPendingOperations();

  /// Resets failed queue items to pending and triggers a sync flush.
  Future<Result<SyncSummary>> retryFailedOperations();

  /// Returns the current number of pending or failed sync operations.
  Future<int> getPendingSyncCount();
}
