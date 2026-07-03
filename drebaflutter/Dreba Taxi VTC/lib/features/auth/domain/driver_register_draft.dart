/// Données du formulaire d'inscription chauffeur, en attente de vérification OTP.
class DriverRegisterDraft {
  const DriverRegisterDraft({
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.license,
    required this.plate,
    required this.serviceType,
    required this.vehicleBrand,
    required this.pinHash,
    required this.locationSharingAccepted,
    required this.profilePhotoUrl,
    required this.identityCardPhotoUrl,
    required this.vehiclePhotoUrl,
    required this.licensePhotoUrl,
    this.email,
    this.vehicleColor,
    this.photoAnalysisReport,
    this.pendingFirebaseUid,
    this.pendingFirebaseEmail,
  });

  final String firstName;
  final String lastName;
  final String phone;
  final String license;
  final String plate;
  final String serviceType;
  final String vehicleBrand;
  final String pinHash;
  final bool locationSharingAccepted;
  final String profilePhotoUrl;
  final String identityCardPhotoUrl;
  final String vehiclePhotoUrl;
  final String licensePhotoUrl;
  final String? email;
  final String? vehicleColor;
  final Map<String, dynamic>? photoAnalysisReport;
  /// Session Google/Apple/email conservée avant OTP téléphone.
  final String? pendingFirebaseUid;
  final String? pendingFirebaseEmail;

  String get fullName => '$firstName $lastName'.trim();
}

/// Arguments de navigation vers l'écran OTP inscription chauffeur.
class DriverRegisterOtpArgs {
  const DriverRegisterOtpArgs({
    required this.draft,
    this.verificationId,
    this.resendToken,
    this.autoVerified = false,
  });

  final DriverRegisterDraft draft;
  final String? verificationId;
  final int? resendToken;

  /// true si Firebase a auto-validé le numéro (Android).
  final bool autoVerified;
}
