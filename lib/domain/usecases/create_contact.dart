import '../entities/contact.dart';
import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class CreateContact {
  const CreateContact(this._repository);

  final ContactsRepository _repository;

  Future<Result<Contact>> call(Contact contact) {
    return _repository.createContact(contact);
  }
}
