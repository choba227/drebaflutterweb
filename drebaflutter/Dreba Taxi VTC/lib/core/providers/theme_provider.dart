import 'package:flutter/material.dart';
import '../services/settings_preferences_service.dart';

/// Notifier pour le thème de l'app. Charge depuis SharedPreferences et notifie
/// quand le thème change pour reconstruire MaterialApp.
final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

/// Charge le thème sauvegardé au démarrage
Future<void> loadSavedTheme() async {
  themeModeNotifier.value = await SettingsPreferencesService.getThemeMode();
}

/// Appeler après changement de thème dans Paramètres pour rafraîchir l'app
Future<void> applyTheme(String theme) async {
  await SettingsPreferencesService.setTheme(theme);
  themeModeNotifier.value = await SettingsPreferencesService.getThemeMode();
}

/// Cycle thème (light → dark → system) pour le raccourci header. Pas de rebuild lourd.
Future<void> cycleTheme() async {
  final current = themeModeNotifier.value;
  final next = switch (current) {
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
    ThemeMode.system => ThemeMode.light,
  };
  themeModeNotifier.value = next;
  await SettingsPreferencesService.setTheme(
    next == ThemeMode.light ? 'light' : next == ThemeMode.dark ? 'dark' : 'system',
  );
}
