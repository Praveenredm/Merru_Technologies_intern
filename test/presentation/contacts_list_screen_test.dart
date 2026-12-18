import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:offline_contacts_manager/core/error/failures.dart';
import 'package:offline_contacts_manager/domain/entities/contact.dart';
import 'package:offline_contacts_manager/domain/entities/paginated_contacts.dart';
import 'package:offline_contacts_manager/domain/entities/result.dart';
import 'package:offline_contacts_manager/presentation/providers/core_providers.dart';
import 'package:offline_contacts_manager/presentation/screens/contacts_list_screen.dart';

import '../helpers/test_fixtures.dart';

void main() {
  late MockContactsRepository mockRepository;
  late StreamController<void> changesController;

  setUp(() {
    mockRepository = MockContactsRepository();
    changesController = StreamController<void>.broadcast();

    when(() => mockRepository.onContactsChanged)
        .thenAnswer((_) => changesController.stream);
    when(() => mockRepository.getPendingSyncCount()).thenAnswer((_) async => 0);
    when(() => mockRepository.cancelOngoingSearch()).thenReturn(null);
  });

  tearDown(() async {
    await changesController.close();
  });

  Widget buildTestableScreen({bool isOnline = true}) {
    return ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepository),
        connectivityStreamProvider.overrideWith((ref) => Stream.value(isOnline)),
      ],
      child: const MaterialApp(
        home: ContactsListScreen(),
      ),
    );
  }

  testWidgets('displays loaded contacts with name, email, and phone',
      (tester) async {
    final contacts = [
      makeContact(
        localId: 'remote_1',
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@analytical.org',
        phone: '+44 20 7946 0958',
      ),
      makeContact(
        localId: 'remote_2',
        firstName: 'Alan',
        lastName: 'Turing',
        email: 'alan@bletchley.uk',
        phone: '+44 19 0864 0404',
        syncStatus: SyncStatus.pending,
      ),
    ];

    when(() => mockRepository.getContactsPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          forceRefresh: any(named: 'forceRefresh'),
        )).thenAnswer(
      (_) async => Success(
        PaginatedContacts(contacts: contacts, total: 2, hasMore: false),
      ),
    );

    await tester.pumpWidget(buildTestableScreen());
    await tester.pumpAndSettle();

    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('ada@analytical.org'), findsOneWidget);
    expect(find.text('Alan Turing'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('shows offline empty state when cache is empty and offline',
      (tester) async {
    when(() => mockRepository.getContactsPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          forceRefresh: any(named: 'forceRefresh'),
        )).thenAnswer(
      (_) async => const Success(
        PaginatedContacts(
          contacts: [],
          total: 0,
          hasMore: false,
          isFromCache: true,
        ),
      ),
    );

    await tester.pumpWidget(buildTestableScreen(isOnline: false));
    await tester.pumpAndSettle();

    expect(find.text('No cached contacts yet'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('shows error state and retries when Retry button is tapped',
      (tester) async {
    var callCount = 0;
    when(() => mockRepository.getContactsPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          forceRefresh: any(named: 'forceRefresh'),
        )).thenAnswer((_) async {
      callCount++;
      if (callCount == 1) {
        return const Err(ServerFailure('Server down', statusCode: 500));
      }
      return Success(
        PaginatedContacts(
          contacts: [makeContact()],
          total: 1,
          hasMore: false,
        ),
      );
    });

    await tester.pumpWidget(buildTestableScreen());
    await tester.pumpAndSettle();

    expect(find.text('Unable to load contacts'), findsOneWidget);
    expect(find.text('Server down'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Ada Lovelace'), findsOneWidget);
  });

  testWidgets('debounces search input so rapid typing triggers only one request',
      (tester) async {
    when(() => mockRepository.getContactsPage(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          forceRefresh: any(named: 'forceRefresh'),
        )).thenAnswer(
      (_) async => Success(
        PaginatedContacts(
          contacts: [makeContact()],
          total: 1,
          hasMore: false,
        ),
      ),
    );
    when(() => mockRepository.searchContacts(any())).thenAnswer(
      (_) async => Success([makeContact(firstName: 'Ada')]),
    );

    await tester.pumpWidget(buildTestableScreen());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'A');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'Ad');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'Ada');

    // Before 350ms debounce elapses, searchContacts should not have been called.
    verifyNever(() => mockRepository.searchContacts(any()));

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    verify(() => mockRepository.searchContacts('Ada')).called(1);
  });
}
