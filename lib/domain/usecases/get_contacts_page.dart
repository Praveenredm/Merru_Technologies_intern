import '../entities/paginated_contacts.dart';
import '../entities/result.dart';
import '../repositories/contacts_repository.dart';

class GetContactsPage {
  const GetContactsPage(this._repository);

  final ContactsRepository _repository;

  Future<Result<PaginatedContacts>> call({
    required int limit,
    required int skip,
    bool forceRefresh = false,
  }) {
    return _repository.getContactsPage(
      limit: limit,
      skip: skip,
      forceRefresh: forceRefresh,
    );
  }
}
