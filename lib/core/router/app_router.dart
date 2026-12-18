import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/contact.dart';
import '../../presentation/screens/contact_detail_screen.dart';
import '../../presentation/screens/contact_form_screen.dart';
import '../../presentation/screens/contacts_list_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const ContactsListScreen(),
      ),
      GoRoute(
        path: '/contacts/new',
        builder: (context, state) => const ContactFormScreen(),
      ),
      GoRoute(
        path: '/contacts/:id',
        builder: (context, state) {
          final id = Uri.decodeComponent(state.pathParameters['id']!);
          return ContactDetailScreen(localId: id);
        },
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) {
              final extra = state.extra;
              return ContactFormScreen(
                existingContact: extra is Contact ? extra : null,
              );
            },
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Text('Route not found: ${state.uri}'),
      ),
    ),
  );
});
