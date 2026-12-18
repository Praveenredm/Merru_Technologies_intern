import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class SyncPendingOperations {
  const SyncPendingOperations(this._repository);

  final ContactsRepository _repository;

  Future<Result<SyncSummary>> call() {
    return _repository.syncPendingOperations();
  }

  Future<Result<SyncSummary>> retryFailed() {
    return _repository.retryFailedOperations();
  }
}
