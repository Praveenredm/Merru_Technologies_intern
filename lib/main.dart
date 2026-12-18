import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/theme/theme_provider.dart';
import 'data/datasources/local/db_factory_stub.dart'
    if (dart.library.io) 'data/datasources/local/db_factory_io.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initDesktopDatabaseFactory();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const ContactsManagerApp(),
    ),
  );
}
