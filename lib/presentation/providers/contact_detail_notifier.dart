import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contacts_repository.dart';
import 'core_providers.dart';

class ContactDetailState {
  const ContactDetailState({
    this.contact,
    this.isLoading = true,
    this.errorMessage,
    this.isDeleting = false,
  });

  final Contact? contact;
  final bool isLoading;
  final String? errorMessage;
  final bool isDeleting;

  ContactDetailState copyWith({
    Contact? contact,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    bool? isDeleting,
  }) {
    return ContactDetailState(
      contact: contact ?? this.contact,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isDeleting: isDeleting ?? this.isDeleting,
    );
  }
}

class ContactDetailNotifier extends StateNotifier<ContactDetailState> {
  ContactDetailNotifier(this._repository, this.localId)
      : super(const ContactDetailState()) {
    _changesSub = _repository.onContactsChanged.listen((_) {
      if (!state.isDeleting) {
        load();
      }
    });
    load();
  }

  final ContactsRepository _repository;
  final String localId;
  StreamSubscription<void>? _changesSub;

  Future<void> load() async {
    state = state.copyWith(isLoading: state.contact == null, clearError: true);
    final result = await _repository.getContactById(localId);
    result.when(
      success: (contact) {
        state = state.copyWith(
          contact: contact,
          isLoading: false,
          clearError: true,
        );
      },
      failure: (failure) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.message,
        );
      },
    );
  }

  Future<bool> deleteContact() async {
    state = state.copyWith(isDeleting: true);
    final result = await _repository.deleteContact(localId);
    return result.when(
      success: (_) => true,
      failure: (failure) {
        state = state.copyWith(
          isDeleting: false,
          errorMessage: failure.message,
        );
        return false;
      },
    );
  }

  Future<void> retrySync() async {
    await _repository.retryFailedOperations();
    await load();
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    super.dispose();
  }
}

final contactDetailNotifierProvider = StateNotifierProvider.autoDispose
    .family<ContactDetailNotifier, ContactDetailState, String>((ref, localId) {
  return ContactDetailNotifier(ref.watch(contactsRepositoryProvider), localId);
});
