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
