/// Met en forme les erreurs d'authentification pour l'utilisateur (évite assertion/id techniques).
class AuthErrorHelper {
  AuthErrorHelper._();

  static String userFriendlyAuthError(String rawMessage) {
    if (rawMessage.trim().isEmpty) {
      return 'Une erreur inattendue s\'est produite. Veuillez réessayer.';
    }
    final lower = rawMessage.toLowerCase();

    if (lower.contains('sms unable') ||
        lower.contains('region enabled') ||
        lower.contains('niger') && lower.contains('sms') ||
        lower.contains('sms region')) {
      return 'L\'envoi de SMS vers le Niger n\'est pas encore autorisé dans Firebase. '
          'Ouvrez Firebase Console → Authentication → Settings → SMS region policy, '
          'puis autorisez le pays Niger (NE). En attendant, connectez-vous avec Google ou e-mail.';
    }

    if (lower.contains('email ou mot de passe') ||
        lower.contains('déjà utilisé') ||
        lower.contains('trop de tentatives') ||
        lower.contains('annulée') ||
        lower.contains('pop-up') ||
        lower.contains('popup') ||
        lower.contains('je ne suis pas un robot') ||
        lower.contains('domaines autorisés') ||
        lower.contains('reCAPTCHA'.toLowerCase()) ||
        lower.contains('recaptcha')) {
      return rawMessage
          .replaceFirst('Exception: ', '')
          .trim();
    }

    if (lower.contains('email-already-in-use')) {
      return 'Cet email est déjà utilisé. Connectez-vous.';
    }
    if (lower.contains('user-not-found') ||
        lower.contains('wrong-password') ||
        lower.contains('invalid-credential') ||
        lower.contains('invalid-login-credentials')) {
      return 'Email ou mot de passe incorrect.';
    }
    if (lower.contains('invalid-verification-code') ||
        lower.contains('code incorrect')) {
      return 'Code incorrect ou expiré. Vérifiez le SMS et réessayez.';
    }

    final isAssertion =
        lower.contains('assertion') || lower.contains('argumenterror');
    final isFailedAssertion =
        lower.contains('failed') && lower.contains('assertion');
    final isPlaySigningConfigError = lower.contains('app identifier') ||
        lower.contains('play integrity') ||
        lower.contains('valid app identifier') ||
        lower.contains('api exception: 10') ||
        lower.contains('developer_error') ||
        lower.contains('12500') ||
        lower.contains('sign_in_failed');
    final isNetworkError = lower.contains('network') ||
        lower.contains('timeout') ||
        lower.contains('unavailable') ||
        lower.contains('networkrequestfailed');
    if (isAssertion || isFailedAssertion) {
      return 'Connexion impossible pour le moment. Réessayez ou utilisez votre numéro et mot de passe.';
    }
    if (isPlaySigningConfigError) {
      return 'Connexion impossible sur cette version de l\'application. Réessayez plus tard ou contactez Dreba.';
    }
    if ((lower.contains('clientid') || lower.contains('driverid')) &&
        (lower.contains('null') ||
            lower.contains('empty') ||
            lower.contains('failed'))) {
      return 'Connexion impossible pour le moment. Réessayez ou utilisez un autre mode de connexion.';
    }
    if (isNetworkError) {
      return 'Connexion impossible. Vérifiez votre connexion internet et réessayez.';
    }
    if (!lower.contains('firebase') &&
        !lower.contains('platformexception') &&
        rawMessage.trim().length <= 160 &&
        !lower.contains('exception')) {
      return rawMessage.trim();
    }
    return 'Une erreur est survenue. Réessayez plus tard.';
  }
}
