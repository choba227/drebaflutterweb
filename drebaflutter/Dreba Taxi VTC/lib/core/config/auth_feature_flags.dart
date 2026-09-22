/// Drapeaux fonctionnels auth — basculer sans retirer le code legacy.
class AuthFeatureFlags {
  AuthFeatureFlags._();

  /// Google, SMS et méthodes alternatives sur l'écran chauffeur.
  static const bool showAlternateAuthMethods = true;

  /// Entrée Réglages pour enrôler le MFA SMS. Le code reste pour une réactivation.
  static const bool showMfaSettings = false;
}
