import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _themePrefKey = 'app_theme_mode';

/// Holds the persisted [ThemeMode] preference (light / dark / system).
class ThemeNotifier extends StateNotifier<ThemeMode> {
  ThemeNotifier(this._prefs) : super(_loadInitial(_prefs));

  final SharedPreferences? _prefs;

  static ThemeMode _loadInitial(SharedPreferences? prefs) {
    final raw = prefs?.getString(_themePrefKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> toggleTheme(Brightness currentBrightness) async {
    final next =
        currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    await _prefs?.setString(
      _themePrefKey,
      next == ThemeMode.dark ? 'dark' : 'light',
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

final themeNotifierProvider =
    StateNotifierProvider<ThemeNotifier, ThemeMode>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return ThemeNotifier(prefs);
});
