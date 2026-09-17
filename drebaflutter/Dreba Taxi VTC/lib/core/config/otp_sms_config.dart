/// Configuration SMS OTP — identité **Taxi Dreba**.
///
/// Le texte réel du SMS est défini dans Firebase Console :
/// Authentication → Templates → SMS verification
/// (ou Identity Platform → Templates si le projet y est migré).
///
/// Obligatoire pour le Niger (+227) :
/// Authentication → Settings → SMS region policy → Allow → Niger (NE).
/// Sans ça, Firebase renvoie « SMS unable to be sent until this region enabled ».
///
/// Modèle SMS à coller dans Firebase (identique client / chauffeur) :
/// Taxi Dreba : %LOGIN_CODE% est votre code de validation. Bienvenue sur Taxi Dreba.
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
      'SMS Taxi Dreba : xxxxxx est votre code de validation. '
      'Bienvenue sur Taxi Dreba.';

  static const String marketingTagline =
      'Votre VTC de confiance au Niger — rapide, fiable, Dréba.';

  static const String driverRegistrationHeadline = 'Confirmez votre numéro';

  static const String driverRegistrationSubtitle =
      'Un code sécurisé vous est envoyé par SMS pour valider votre téléphone '
      'et finaliser votre inscription chauffeur Taxi Dreba.';

  static const String driverMarketingTagline =
      'Rejoignez la flotte Taxi Dreba — gagnez plus, roulez en confiance.';

  /// Corps SMS réel (à coller dans Firebase, placeholder %LOGIN_CODE%).
  static const String firebaseSmsTemplate =
      'Taxi Dreba : %LOGIN_CODE% est votre code de validation. Bienvenue sur Taxi Dreba.';

  static const String firebaseDriverTemplateRecommendation = firebaseSmsTemplate;

  static const String firebaseTemplateRecommendation = firebaseSmsTemplate;

  /// Aperçu in-app du SMS (le SMS opérateur suit [firebaseSmsTemplate]).
  static String smsBodyPreview([String codePlaceholder = 'xxxxxx']) =>
      'Taxi Dreba : $codePlaceholder est votre code de validation. Bienvenue sur Taxi Dreba.';
}
