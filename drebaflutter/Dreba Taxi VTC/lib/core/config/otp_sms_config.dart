/// Configuration SMS OTP — identité **Taxi Dreba**.
///
/// Le texte réel du SMS est défini dans Firebase Console :
/// Authentication → Modèles → Vérification par SMS
///
/// Obligatoire pour le Niger (+227) :
/// Authentication → Settings → SMS region policy → Allow → Niger (NE).
/// Sans ça, Firebase renvoie « SMS unable to be sent until this region enabled ».
///
/// Modèle recommandé (français) :
/// « Taxi Dreba — Votre code : %LOGIN_CODE%. Bienvenue !
/// Réservez votre course en quelques secondes. Ne partagez jamais ce code. »
///
/// Nom expéditeur : configurer « Taxi Dreba » selon votre pays/opérateur
/// (Firebase / Identity Platform ou fournisseur SMS agréé).
class OtpSmsConfig {
  OtpSmsConfig._();

  static const String senderDisplayName = 'Taxi Dreba';

  static const String registrationHeadline = 'Vérifiez votre numéro';

  static const String registrationSubtitle =
      'Un code sécurisé vous est envoyé par SMS pour confirmer votre numéro '
      'et activer votre compte Taxi Dreba.';

  static const String smsPreviewHint =
      'Vous recevrez un SMS de Taxi Dreba avec votre code à 6 chiffres.';

  static const String marketingTagline =
      'Votre VTC de confiance au Niger — rapide, fiable, Dréba.';

  static const String driverRegistrationHeadline = 'Confirmez votre numéro';

  static const String driverRegistrationSubtitle =
      'Un code sécurisé vous est envoyé par SMS pour valider votre téléphone '
      'et finaliser votre inscription chauffeur Taxi Dreba.';

  static const String driverMarketingTagline =
      'Rejoignez la flotte Taxi Dreba — gagnez plus, roulez en confiance.';

  static const String firebaseDriverTemplateRecommendation =
      'Taxi Dreba — Votre code : %LOGIN_CODE%. '
      'Bienvenue chauffeur ! Finalisez votre inscription. '
      'Ne partagez jamais ce code.';

  /// Texte affiché in-app (le SMS réel utilise le modèle Firebase ci-dessus).
  static String smsBodyPreview(String codePlaceholder) =>
      '$senderDisplayName — Votre code : $codePlaceholder. '
      'Bienvenue ! Réservez votre course en quelques secondes. '
      'Ne partagez jamais ce code.';

  static const String firebaseTemplateRecommendation =
      'Taxi Dreba — Votre code : %LOGIN_CODE%. Bienvenue ! '
      'Réservez votre course en quelques secondes. Ne partagez jamais ce code.';
}
