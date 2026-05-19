import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/settings_preferences_service.dart';

/// Gère la langue de l'app (persistée via SharedPreferences).
///
/// - `null` = suivre la langue système si supportée, sinon fallback fr.
/// - `Locale('fr'|'en'|'ha'|'ar')` = langue forcée.
class LocaleController extends Notifier<Locale?> {
  static const _supported = <String>{'fr', 'en', 'ha', 'ar'};

  @override
  Locale? build() {
    unawaited(_loadFromPrefs());
    return null;
  }

  Future<void> _loadFromPrefs() async {
    try {
      final code = (await SettingsPreferencesService.getLanguage()).trim();
      if (_supported.contains(code)) {
        state = Locale(code);
      } else {
        state = const Locale('fr');
      }
    } catch (_) {
      state = const Locale('fr');
    }
  }

  /// Met à jour la langue. Ne met pas à jour l'état (donc pas de rebuild) si la langue est déjà celle-ci.
  Future<void> setLanguageCode(String code) async {
    final c = code.trim().toLowerCase();
    if (!_supported.contains(c)) return;
    if (state?.languageCode == c) return; // Évite un rebuild inutile si même langue
    state = Locale(c);
    await SettingsPreferencesService.setLanguage(c);
  }
}

final localeProvider =
    NotifierProvider<LocaleController, Locale?>(LocaleController.new);
