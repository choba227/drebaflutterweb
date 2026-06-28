/// Drapeaux fonctionnels auth — basculer sans retirer le code legacy.
class AuthFeatureFlags {
  AuthFeatureFlags._();

  /// Google, SMS et email masqués : téléphone + PIN uniquement.
  static const bool showAlternateAuthMethods = false;
}
