/// Met en forme les erreurs d'authentification pour l'utilisateur (évite assertion/id techniques).
class AuthErrorHelper {
  AuthErrorHelper._();

  static String _normalizeAuthCode(String? code) {
    var value = (code ?? '').trim().toLowerCase();
    if (value.startsWith('auth/')) value = value.substring(5);
    return value;
  }

  static String userFriendlyAuthError(String rawMessage, [String? code]) {
    final cleaned = rawMessage
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^\[firebase_auth/[^\]]+\]\s*'), '')
        .trim();
    final lower = '$cleaned ${code ?? ''}'.toLowerCase();
    final normalizedCode = _normalizeAuthCode(code);
    final codeFromMessage = _normalizeAuthCode(
      RegExp(r'(?:auth/|firebase_auth/)([a-z0-9-]+)')
          .firstMatch(lower)
          ?.group(1),
    );
    final authCode =
        normalizedCode.isNotEmpty ? normalizedCode : codeFromMessage;

    if (cleaned.trim().isEmpty && authCode.isEmpty) {
      return 'Impossible d\'envoyer le code SMS. Vérifiez le numéro et le réseau, puis réessayez.';
    }

    if (authCode == 'too-many-requests' ||
        lower.contains('too-many-requests') ||
        lower.contains('too many requests')) {
      return 'Trop de tentatives SMS. Attendez quelques minutes puis réessayez.';
    }
    if (authCode == 'quota-exceeded' || lower.contains('quota-exceeded')) {
      return 'Quota SMS Firebase atteint. Réessayez plus tard ou utilisez Google / e-mail.';
    }
    if (authCode == 'billing-not-enabled' ||
        lower.contains('billing-not-enabled')) {
      return 'L\'envoi de SMS Firebase nécessite un projet avec facturation (plan Blaze). '
          'En attendant, connectez-vous avec Google ou e-mail.';
    }
    if (authCode == 'operation-not-allowed' ||
        lower.contains('operation-not-allowed') ||
        (lower.contains('sign in method') && lower.contains('not available'))) {
      return 'La connexion par téléphone n\'est pas activée pour cette région ou ce projet. '
          'Dans Firebase → Authentication, activez Téléphone et autorisez le Niger (NE).';
    }
    if (authCode == 'invalid-phone-number' ||
        lower.contains('invalid-phone-number')) {
      return 'Numéro invalide. Utilisez 8 chiffres nigériens (ex: 87776776).';
    }
    if (authCode == 'missing-client-identifier' ||
        authCode == 'missing-app-credential' ||
        authCode == 'app-not-authorized' ||
        lower.contains('missing-client-identifier') ||
        lower.contains('missing-app-credential')) {
      return 'Cette application n\'est pas reconnue par Firebase pour l\'envoi SMS. '
          'Vérifiez le package com.dreba.taxivtc et les empreintes SHA-1 / SHA-256.';
    }
    if (authCode == 'network-request-failed' ||
        lower.contains('network-request-failed')) {
      return 'Connexion internet indisponible. Vérifiez le réseau et réessayez.';
    }
    if (authCode == 'web-context-cancelled') {
      return 'Vérification reCAPTCHA annulée. Réessayez et validez la case de sécurité.';
    }

    if (lower.contains('requested action is invalid') ||
        lower.contains('api_key_http_referrer_blocked') ||
        lower.contains('requests from referer') ||
        lower.contains('unable to verify that the app domain')) {
      return 'Connexion Google impossible : le domaine ou la clé API n\'est pas autorisé. '
          'Ajoutez ce site (et localhost) dans Firebase → Authentication → Authorized domains, '
          'et les origines JavaScript du client OAuth web. Puis réessayez.';
    }

    if (lower.contains('sms unable') ||
        lower.contains('region enabled') ||
        (lower.contains('niger') && lower.contains('sms')) ||
        lower.contains('sms region') ||
        lower.contains('sms_region') ||
        authCode.contains('17006')) {
      return 'L\'envoi de SMS vers le Niger n\'est pas encore autorisé dans Firebase. '
          'Ouvrez Firebase Console → Authentication → Settings → SMS region policy, '
          'puis autorisez le pays Niger (NE). En attendant, connectez-vous avec Google ou e-mail.';
    }

    if (authCode == 'captcha-check-failed' ||
        authCode == 'invalid-app-credential' ||
        authCode == 'unauthorized-domain' ||
        lower.contains('captcha-check-failed') ||
        lower.contains('invalid-app-credential') ||
        lower.contains('unauthorized-domain') ||
        lower.contains('unauthorized domain') ||
        lower.contains('recaptcha') ||
        lower.contains('no dom element')) {
      if (authCode == 'unauthorized-domain' ||
          lower.contains('unauthorized-domain') ||
          lower.contains('unauthorized domain')) {
        return 'Ce site n\'est pas autorisé pour l\'envoi de SMS. '
            'Ajoutez le domaine dans Firebase → Authentication → Authorized domains.';
      }
      return 'Vérification reCAPTCHA impossible. Cochez « Je ne suis pas un robot » '
          'en bas de l\'écran, autorisez les scripts Google, puis réessayez.';
    }

    if (lower.contains('email ou mot de passe') ||
        lower.contains('déjà utilisé') ||
        lower.contains('trop de tentatives') ||
        lower.contains('annulée') ||
        lower.contains('pop-up') ||
        lower.contains('popup') ||
        lower.contains('je ne suis pas un robot') ||
        lower.contains('domaines autorisés')) {
      return cleaned.isNotEmpty ? cleaned : rawMessage.trim();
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
    if (authCode == 'multi-factor-auth-required' ||
        authCode == 'second-factor-required' ||
        lower.contains('multi-factor-auth-required') ||
        lower.contains('second factor is required') ||
        lower.contains('proof of ownership of a second factor')) {
      return 'Une vérification SMS est requise pour terminer la connexion. '
          'Saisissez le code envoyé sur votre numéro enregistré.';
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
      if (lower.contains('recaptcha') || lower.contains('dom element')) {
        return 'Vérification reCAPTCHA impossible. Rechargez la page, puis cochez '
            '« Je ne suis pas un robot » en bas de l\'écran.';
      }
      return 'Connexion impossible pour le moment. Réessayez ou utilisez votre numéro et mot de passe.';
    }
    if (isPlaySigningConfigError) {
      return 'Vérification de sécurité Android échouée (Play Integrity / SHA). '
          'Enregistrez les empreintes SHA-1/SHA-256 (debug + App Signing Play) '
          'dans Firebase pour com.dreba.taxivtc, et placez android/app/google-services.json. '
          'Réessayez ou utilisez e-mail.';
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
    if (cleaned.isNotEmpty &&
        cleaned.length <= 280 &&
        !lower.contains('firebase_auth') &&
        !lower.contains('platformexception') &&
        !RegExp(r'^exception$', caseSensitive: false).hasMatch(cleaned)) {
      return cleaned;
    }
    return 'Impossible d\'envoyer le code SMS. Vérifiez le numéro, le réseau, puis réessayez.';
  }

  /// À utiliser dans les `catch` auth (SMS, Google, e-mail) sans tronquer le message.
  static String fromException(
    Object e, [
    String fallback = 'Une erreur est survenue.',
  ]) {
    final raw = e.toString();
    final friendly = userFriendlyAuthError(raw);
    final cleaned = friendly
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .trim();
    if (cleaned.isEmpty ||
        cleaned.toLowerCase() == 'exception' ||
        cleaned.toLowerCase() == 'error') {
      return fallback;
    }
    return cleaned;
  }
}
