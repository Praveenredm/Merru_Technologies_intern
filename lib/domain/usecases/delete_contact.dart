import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class DeleteContact {
  const DeleteContact(this._repository);

  final ContactsRepository _repository;

  Future<Result<void>> call(String localId) {
    return _repository.deleteContact(localId);
  }
}
