import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:offline_contacts_manager/domain/entities/contact.dart';
import 'package:offline_contacts_manager/domain/entities/result.dart';
import 'package:offline_contacts_manager/presentation/providers/core_providers.dart';
import 'package:offline_contacts_manager/presentation/screens/contact_form_screen.dart';

import '../helpers/test_fixtures.dart';

void main() {
  late MockContactsRepository mockRepository;

  setUpAll(() {
    registerFallbackValue(makeContact());
  });

  setUp(() {
    mockRepository = MockContactsRepository();
  });

  Widget buildTestableForm() {
    return ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepository),
      ],
      child: const MaterialApp(
        home: ContactFormScreen(),
      ),
    );
  }

  testWidgets('validates required name, email format, and phone format inline',
      (tester) async {
    await tester.pumpWidget(buildTestableForm());

    // Submit empty form
    await tester.tap(find.byKey(const Key('saveContactButton')));
    await tester.pumpAndSettle();

    expect(find.text('First name is required.'), findsOneWidget);
    expect(find.text('Email address is required.'), findsOneWidget);
    expect(find.text('Phone number is required.'), findsOneWidget);

    // Enter invalid email and invalid phone
    await tester.enterText(find.byKey(const Key('firstNameField')), 'Ada');
    await tester.enterText(find.byKey(const Key('emailField')), 'not-an-email');
    await tester.enterText(find.byKey(const Key('phoneField')), '123');
    await tester.tap(find.byKey(const Key('saveContactButton')));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a valid email address (e.g. name@example.com).'),
      findsOneWidget,
    );
    expect(
      find.text('Enter a valid phone number (7–15 digits).'),
      findsOneWidget,
    );

    verifyNever(() => mockRepository.createContact(any()));
  });

  testWidgets('prevents duplicate submission when Save is tapped twice rapidly',
      (tester) async {
    final completer = Completer<Result<Contact>>();
    when(() => mockRepository.createContact(any())).thenAnswer(
      (_) => completer.future,
    );

    await tester.pumpWidget(buildTestableForm());

    await tester.enterText(find.byKey(const Key('firstNameField')), 'Ada');
    await tester.enterText(
      find.byKey(const Key('emailField')),
      'ada@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('phoneField')),
      '+1 555 123 4567',
    );

    // First tap starts submission
    await tester.tap(find.byKey(const Key('saveContactButton')));
    await tester.pump();

    // Second tap while still submitting should be ignored
    await tester.tap(find.byKey(const Key('saveContactButton')));
    await tester.pump();

    verify(() => mockRepository.createContact(any())).called(1);

    completer.complete(Success(makeContact(localId: 'local_1')));
    await tester.pumpAndSettle();
  });
}
