import '../entities/contact.dart';
import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class SearchContacts {
  const SearchContacts(this._repository);

  final ContactsRepository _repository;

  Future<Result<List<Contact>>> call(String query) {
    return _repository.searchContacts(query);
  }

  void cancelOngoing() => _repository.cancelOngoingSearch();
}
