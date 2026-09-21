/// Données du formulaire d'inscription client, en attente de vérification OTP.
class ClientRegisterDraft {
  const ClientRegisterDraft({
    required this.phone,
    required this.pin,
    required this.firstName,
    required this.lastName,
    this.email,
    this.referralCode,
  });

  final String phone;

  /// Secret local consommé par l'OTP existant (registerClient / loginClient).
  /// À l'étape 1 c'est un bootstrap invisible, remplacé par le mot de passe
  /// choisi (et confirmé) à l'étape 3. Ne jamais l'afficher.
  final String pin;
  final String firstName;
  final String lastName;
  final String? email;
  final String? referralCode;

  String get fullName => '$firstName $lastName'.trim();
}

/// Arguments de navigation vers l'écran OTP inscription.
class ClientRegisterOtpArgs {
  const ClientRegisterOtpArgs({
    required this.draft,
    this.verificationId,
    this.resendToken,
    this.autoVerified = false,
  });

  final ClientRegisterDraft draft;
  final String? verificationId;
  final int? resendToken;

  /// true si Firebase a auto-validé le numéro (Android).
  final bool autoVerified;
}
