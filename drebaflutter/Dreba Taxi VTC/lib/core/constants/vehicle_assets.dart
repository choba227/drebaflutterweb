/// Chemins des illustrations véhicules (kit Figma Dreba).
///
/// SVG Figma dans [kVehiclesFolder] : `simple.svg`, `standard.svg`, `vip.svg`
class VehicleAssets {
  VehicleAssets._();

  static const String kVehiclesFolder = 'assets/vehicles';
  static const String kLegacyIconsFolder = 'assets/icons';

  /// Active le kit vectoriel Figma pour les types listés dans [figmaSvgTypes].
  static const bool useFigmaVectorKit = true;

  /// Types avec export SVG Figma déposé dans [kVehiclesFolder].
  static const Set<String> figmaSvgTypes = {'simple', 'standard', 'vip'};

  /// Marqueurs carte : `map_simple.svg` (simple + vip), `map_standard.svg`.
  static const Set<String> figmaMapSvgTypes = {'simple', 'standard', 'vip'};

  static const Set<String> _knownTypes = {'SIMPLE', 'STANDARD', 'VIP'};

  static String normalizeType(String? serviceType) {
    final type = (serviceType ?? '').toUpperCase().trim();
    if (_knownTypes.contains(type)) return type;
    return 'SIMPLE';
  }

  /// Illustration pleine (réservation, onboarding, fiches chauffeur…).
  static String illustrationPath(String? serviceType) {
    final type = normalizeType(serviceType);
    final key = type.toLowerCase();
    if (useFigmaVectorKit && figmaSvgTypes.contains(key)) {
      return '$kVehiclesFolder/$key.svg';
    }
    return '$kLegacyIconsFolder/$type.png';
  }

  /// Icône carte Google Maps (orientation nord = haut du bitmap).
  static String mapMarkerPath(String? serviceType) {
    final type = normalizeType(serviceType);
    if (useFigmaVectorKit && figmaMapSvgTypes.contains(type.toLowerCase())) {
      if (type == 'STANDARD') {
        return '$kVehiclesFolder/map_standard.svg';
      }
      return '$kVehiclesFolder/map_simple.svg';
    }
    return illustrationPath(serviceType);
  }

  static bool isSvgPath(String path) => path.toLowerCase().endsWith('.svg');
}