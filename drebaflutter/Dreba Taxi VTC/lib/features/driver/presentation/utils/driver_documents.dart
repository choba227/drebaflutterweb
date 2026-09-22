import '../../../../core/models/driver_model.dart';

enum DriverDocumentKind {
  license,
  identityCard,
  vehicle,
}

/// Pièce consultable / remplaçable depuis « Mes documents ».
class DriverDocumentItem {
  const DriverDocumentItem({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.photoUrl,
    required this.firestoreField,
    required this.storageFolder,
  });

  final DriverDocumentKind kind;
  final String title;
  final String subtitle;
  final String? photoUrl;
  final String firestoreField;
  final String storageFolder;

  bool get hasPhoto {
    final url = photoUrl?.trim();
    return url != null && url.isNotEmpty;
  }

  String get statusLabel => hasPhoto ? 'Fourni' : 'Manquant';

  String get actionLabel => hasPhoto ? 'Remplacer' : 'Ajouter';
}

/// Catalogue des documents chauffeur déjà collectés à l'inscription.
List<DriverDocumentItem> driverDocumentsOf(Driver driver) {
  return [
    DriverDocumentItem(
      kind: DriverDocumentKind.license,
      title: 'Permis de conduire',
      subtitle: _labeled('N°', driver.license),
      photoUrl: driver.licensePhotoUrl,
      firestoreField: 'licensePhotoUrl',
      storageFolder: 'license',
    ),
    DriverDocumentItem(
      kind: DriverDocumentKind.identityCard,
      title: 'Carte nationale d\'identité',
      subtitle: 'Pièce d\'identité officielle',
      photoUrl: driver.identityCardPhotoUrl,
      firestoreField: 'identityCardPhotoUrl',
      storageFolder: 'identity_card',
    ),
    DriverDocumentItem(
      kind: DriverDocumentKind.vehicle,
      title: 'Photo du véhicule',
      subtitle: _vehicleSubtitle(driver),
      photoUrl: driver.vehiclePhotoUrl,
      firestoreField: 'vehiclePhotoUrl',
      storageFolder: 'vehicle',
    ),
  ];
}

String _labeled(String prefix, String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return 'Numéro non renseigné';
  return '$prefix $trimmed';
}

String _vehicleSubtitle(Driver driver) {
  final parts = <String>[
    if ((driver.vehicleBrand ?? '').trim().isNotEmpty) driver.vehicleBrand!.trim(),
    if ((driver.vehicleColor ?? '').trim().isNotEmpty) driver.vehicleColor!.trim(),
    if ((driver.plate ?? '').trim().isNotEmpty) driver.plate!.trim(),
  ];
  if (parts.isEmpty) return 'Véhicule utilisé pour les courses';
  return parts.join(' · ');
}
