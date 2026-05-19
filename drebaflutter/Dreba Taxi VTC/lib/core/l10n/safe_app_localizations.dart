import 'package:flutter/material.dart';
import 'package:dreba_taxi_vtc/l10n/app_localizations.dart';

export 'package:dreba_taxi_vtc/l10n/app_localizations.dart' show AppLocalizations;

/// Retourne [AppLocalizations] pour [context], ou le français en secours.
///
/// À utiliser partout à la place de [AppLocalizations.of] pour éviter les
/// plantages au changement de langue (context invalide ou Localizations non prêt).
/// Ce fichier n'est pas généré : il ne sera pas écrasé par `flutter gen-l10n`.
AppLocalizations safeAppLocalizations(BuildContext context) {
  final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
  return l ?? lookupAppLocalizations(const Locale('fr'));
}
