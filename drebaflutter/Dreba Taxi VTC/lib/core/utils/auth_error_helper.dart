/// Met en forme les erreurs d'authentification pour l'utilisateur (évite assertion/id techniques).
class AuthErrorHelper {
  AuthErrorHelper._();

  static String userFriendlyAuthError(String rawMessage) {
    if (rawMessage.trim().isEmpty) {
      return 'Une erreur inattendue s\'est produite. Veuillez réessayer.';
    }
    final lower = rawMessage.toLowerCase();
    final isAssertion =
        lower.contains('assertion') || lower.contains('argumenterror');
    final isFailedAssertion =
        lower.contains('failed') && lower.contains('assertion');
    final isPlaySigningConfigError = lower.contains('app identifier') ||
        lower.contains('play integrity') ||
        lower.contains('recaptcha') ||
        lower.contains('valid app identifier') ||
        lower.contains('api exception: 10') ||
        lower.contains('developer_error') ||
        lower.contains('12500') ||
        lower.contains('sign_in_failed');
    final isNetworkError = lower.contains('network') ||
        lower.contains('timeout') ||
        lower.contains('unavailable') ||
        lower.contains('networkrequestfailed');
    // Erreurs internes / assertions techniques → message simple.
    if (isAssertion || isFailedAssertion) {
      return 'Connexion impossible pour le moment. Réessayez ou utilisez votre numéro et mot de passe.';
    }
    // Erreurs de configuration Play / Firebase → message générique pour l'utilisateur.
    if (isPlaySigningConfigError) {
      return 'Connexion impossible sur cette version de l\'application. Réessayez plus tard ou contactez Dreba.';
    }
    // Erreurs de modèle de données (clientId/driverId manquants, etc.).
    if ((lower.contains('clientid') || lower.contains('driverid')) &&
        (lower.contains('null') ||
            lower.contains('empty') ||
            lower.contains('failed'))) {
      return 'Connexion impossible pour le moment. Réessayez ou utilisez un autre mode de connexion.';
    }
    // Problèmes réseau courants.
    if (isNetworkError) {
      return 'Connexion impossible. Vérifiez votre connexion internet et réessayez.';
    }
    // Par défaut, si le message ressemble déjà à une phrase utilisateur (court, sans mots techniques), on le garde.
    if (!lower.contains('firebase') &&
        !lower.contains('platformexception') &&
        rawMessage.trim().length <= 120 &&
        !lower.contains('exception')) {
      return rawMessage.trim();
    }
    // Fallback ultra simple pour les autres cas.
    return 'Une erreur est survenue. Réessayez plus tard.';
  }
}
