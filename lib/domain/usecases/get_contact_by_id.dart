import '../entities/contact.dart';
import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class GetContactById {
  const GetContactById(this._repository);

  final ContactsRepository _repository;

  Future<Result<Contact>> call(String localId) {
    return _repository.getContactById(localId);
  }
}
