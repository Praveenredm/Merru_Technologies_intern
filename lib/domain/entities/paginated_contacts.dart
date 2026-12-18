import 'package:equatable/equatable.dart';

import 'contact.dart';

/// Page result returned by the repository, always sourced from local storage.
class PaginatedContacts extends Equatable {
  const PaginatedContacts({
    required this.contacts,
    required this.total,
    required this.hasMore,
    this.isFromCache = false,
    this.warningMessage,
  });

  final List<Contact> contacts;
  final int total;
  final bool hasMore;
  final bool isFromCache;
  final String? warningMessage;

  @override
  List<Object?> get props => [
        contacts,
        total,
        hasMore,
        isFromCache,
        warningMessage,
      ];
}
