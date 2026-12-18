import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contacts_repository.dart';
import 'core_providers.dart';

class ContactFormState {
  const ContactFormState({
    this.isSubmitting = false,
    this.errorMessage,
  });

  final bool isSubmitting;
  final String? errorMessage;

  ContactFormState copyWith({
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ContactFormState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ContactFormNotifier extends StateNotifier<ContactFormState> {
  ContactFormNotifier(this._repository) : super(const ContactFormState());

  final ContactsRepository _repository;

  /// Saves a new or edited contact. Prevents duplicate submissions when tapped rapidly.
  Future<Contact?> submit({
    Contact? existingContact,
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    String? companyName,
    String? jobTitle,
    String? city,
  }) async {
    if (state.isSubmitting) return null;

    state = state.copyWith(isSubmitting: true, clearError: true);

    final now = DateTime.now().toUtc();
    final contact = (existingContact ??
            Contact(
              localId: '',
              firstName: firstName.trim(),
              lastName: lastName.trim(),
              email: email.trim(),
              phone: phone.trim(),
              updatedAt: now,
            ))
        .copyWith(
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      email: email.trim(),
      phone: phone.trim(),
      companyName:
          companyName?.trim().isEmpty == true ? null : companyName?.trim(),
      jobTitle: jobTitle?.trim().isEmpty == true ? null : jobTitle?.trim(),
      city: city?.trim().isEmpty == true ? null : city?.trim(),
      updatedAt: now,
    );

    final result = existingContact == null
        ? await _repository.createContact(contact)
        : await _repository.updateContact(contact);

    return result.when(
      success: (saved) {
        state = state.copyWith(isSubmitting: false);
        return saved;
      },
      failure: (failure) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        );
        return null;
      },
    );
  }
}

final contactFormNotifierProvider = StateNotifierProvider.autoDispose<
    ContactFormNotifier, ContactFormState>((ref) {
  return ContactFormNotifier(ref.watch(contactsRepositoryProvider));
});
