class NigerLocation {
  final String id;
  final String name;
  final String type; // 'region' ou 'department'
  final String? parentId; // Pour les départements, référence à la région
  final double? latitude;
  final double? longitude;

  NigerLocation({
    required this.id,
    required this.name,
    required this.type,
    this.parentId,
    this.latitude,
    this.longitude,
  });

  factory NigerLocation.fromMap(Map<String, dynamic> map) {
    return NigerLocation(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      type: map['type'] ?? '',
      parentId: map['parentId'],
      latitude: map['latitude']?.toDouble(),
      longitude: map['longitude']?.toDouble(),
    );
  }
}

class NigerLocationsService {
  static final List<NigerLocation> _locations = [
    // Régions
    NigerLocation(id: 'niamey', name: 'Niamey', type: 'region', latitude: 13.5116, longitude: 2.1254),
    NigerLocation(id: 'agadez', name: 'Agadez', type: 'region', latitude: 16.9742, longitude: 7.9908),
    NigerLocation(id: 'diffa', name: 'Diffa', type: 'region', latitude: 13.3156, longitude: 12.6111),
    NigerLocation(id: 'dosso', name: 'Dosso', type: 'region', latitude: 13.0444, longitude: 3.1944),
    NigerLocation(id: 'maradi', name: 'Maradi', type: 'region', latitude: 13.4833, longitude: 7.1000),
    NigerLocation(id: 'tahoua', name: 'Tahoua', type: 'region', latitude: 14.8889, longitude: 5.2694),
    NigerLocation(id: 'tillaberi', name: 'Tillabéri', type: 'region', latitude: 14.2111, longitude: 1.4544),
    NigerLocation(id: 'zinder', name: 'Zinder', type: 'region', latitude: 13.8053, longitude: 8.9883),
    
    // Départements de Niamey
    NigerLocation(id: 'niamey_commune', name: 'Niamey (Commune)', type: 'department', parentId: 'niamey'),
    
    // Départements d'Agadez
    NigerLocation(id: 'agadez_dept', name: 'Agadez', type: 'department', parentId: 'agadez'),
    NigerLocation(id: 'arlit', name: 'Arlit', type: 'department', parentId: 'agadez'),
    NigerLocation(id: 'bilma', name: 'Bilma', type: 'department', parentId: 'agadez'),
    NigerLocation(id: 'tchirozerine', name: 'Tchirozérine', type: 'department', parentId: 'agadez'),
    
    // Départements de Diffa
    NigerLocation(id: 'diffa_dept', name: 'Diffa', type: 'department', parentId: 'diffa'),
    NigerLocation(id: 'maine_soroa', name: 'Mainé-Soroa', type: 'department', parentId: 'diffa'),
    NigerLocation(id: 'nguigmi', name: 'N\'guigmi', type: 'department', parentId: 'diffa'),
    
    // Départements de Dosso
    NigerLocation(id: 'dosso_dept', name: 'Dosso', type: 'department', parentId: 'dosso'),
    NigerLocation(id: 'boboye', name: 'Boboye', type: 'department', parentId: 'dosso'),
    NigerLocation(id: 'dogondoutchi', name: 'Dogondoutchi', type: 'department', parentId: 'dosso'),
    NigerLocation(id: 'gaya', name: 'Gaya', type: 'department', parentId: 'dosso'),
    NigerLocation(id: 'loga', name: 'Loga', type: 'department', parentId: 'dosso'),
    
    // Départements de Maradi
    NigerLocation(id: 'maradi_dept', name: 'Maradi', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'aguie', name: 'Aguie', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'dakoro', name: 'Dakoro', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'guidan_roumdji', name: 'Guidan Roumdji', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'madarounfa', name: 'Madarounfa', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'mayahi', name: 'Mayahi', type: 'department', parentId: 'maradi'),
    NigerLocation(id: 'tessaoua', name: 'Tessaoua', type: 'department', parentId: 'maradi'),
    
    // Départements de Tahoua
    NigerLocation(id: 'tahoua_dept', name: 'Tahoua', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'abalak', name: 'Abalak', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'birni_n_konni', name: 'Birni N\'Konni', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'bouza', name: 'Bouza', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'illela', name: 'Illéla', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'keita', name: 'Keita', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'madaoua', name: 'Madaoua', type: 'department', parentId: 'tahoua'),
    NigerLocation(id: 'tchintabaraden', name: 'Tchintabaraden', type: 'department', parentId: 'tahoua'),
    
    // Départements de Tillabéri
    NigerLocation(id: 'tillaberi_dept', name: 'Tillabéri', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'ayorou', name: 'Ayorou', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'bankilare', name: 'Bankilaré', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'filingué', name: 'Filingué', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'kollo', name: 'Kollo', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'ouallam', name: 'Ouallam', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'say', name: 'Say', type: 'department', parentId: 'tillaberi'),
    NigerLocation(id: 'téra', name: 'Téra', type: 'department', parentId: 'tillaberi'),
    
    // Départements de Zinder
    NigerLocation(id: 'zinder_dept', name: 'Zinder', type: 'department', parentId: 'zinder'),
    NigerLocation(id: 'goure', name: 'Gouré', type: 'department', parentId: 'zinder'),
    NigerLocation(id: 'magaria', name: 'Magaria', type: 'department', parentId: 'zinder'),
    NigerLocation(id: 'matameye', name: 'Matameye', type: 'department', parentId: 'zinder'),
    NigerLocation(id: 'mirriah', name: 'Mirriah', type: 'department', parentId: 'zinder'),
    NigerLocation(id: 'tanout', name: 'Tanout', type: 'department', parentId: 'zinder'),
  ];

  /// Retourne toutes les régions
  static List<NigerLocation> getRegions() {
    return _locations.where((loc) => loc.type == 'region').toList();
  }

  /// Retourne tous les départements
  static List<NigerLocation> getDepartments() {
    return _locations.where((loc) => loc.type == 'department').toList();
  }

  /// Retourne les départements d'une région spécifique
  static List<NigerLocation> getDepartmentsByRegion(String regionId) {
    return _locations.where((loc) => loc.type == 'department' && loc.parentId == regionId).toList();
  }

  /// Recherche une localisation par nom (insensible à la casse)
  static NigerLocation? findLocationByName(String name) {
    try {
      return _locations.firstWhere(
        (loc) => loc.name.toLowerCase().contains(name.toLowerCase()),
      );
    } catch (e) {
      return null;
    }
  }

  /// Recherche une localisation par ID
  static NigerLocation? findLocationById(String id) {
    try {
      return _locations.firstWhere((loc) => loc.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Retourne la localisation la plus proche d'une position GPS
  static NigerLocation? findNearestLocation(double latitude, double longitude) {
    if (_locations.isEmpty) return null;

    double minDistance = double.infinity;
    NigerLocation? nearest;

    for (var location in _locations) {
      if (location.latitude == null || location.longitude == null) continue;

      final distance = _calculateDistance(
        latitude,
        longitude,
        location.latitude!,
        location.longitude!,
      );

      if (distance < minDistance) {
        minDistance = distance;
        nearest = location;
      }
    }

    return nearest;
  }

  /// Calcule la distance entre deux points GPS (en km)
  static double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371; // Rayon de la Terre en km

    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);

    final a = (dLat / 2).sin() * (dLat / 2).sin() +
        _toRadians(lat1).cos() *
            _toRadians(lat2).cos() *
            (dLon / 2).sin() *
            (dLon / 2).sin();

    final c = 2 * (a.sqrt()).atan2((1 - a).sqrt());

    return earthRadius * c;
  }

  static double _toRadians(double degrees) {
    return degrees * (3.141592653589793 / 180);
  }
}

extension MathExtension on double {
  double sin() {
    // Utiliser la formule de Taylor pour sin (approximation)
    final x = this;
    return x - (x * x * x) / 6 + (x * x * x * x * x) / 120;
  }
  
  double cos() {
    // Utiliser la formule de Taylor pour cos (approximation)
    final x = this;
    return 1 - (x * x) / 2 + (x * x * x * x) / 24;
  }
  
  double sqrt() {
    if (this < 0) return 0;
    if (this == 0) return 0;
    double x = this;
    double y = (x + 1) / 2;
    while (y < x) {
      x = y;
      y = (x + this / x) / 2;
    }
    return x;
  }
  
  double atan2(double other) {
    // Approximation simple de atan2
    if (other == 0) return this >= 0 ? 1.5708 : -1.5708;
    return (this / other).atan();
  }
  
  double atan() {
    // Approximation de atan
    final x = this;
    if (x.abs() < 1) {
      return x - (x * x * x) / 3 + (x * x * x * x * x) / 5;
    }
    return 1.5708 - (1 / x).atan();
  }
}
