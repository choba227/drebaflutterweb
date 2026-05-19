import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Limites géographiques de la zone de service (Niamey).
/// Source unique (DRY) pour cartes, recherche d'adresse et validation.
class MapBounds {
  MapBounds._();

  static const double minLat = 13.40;
  static const double maxLat = 13.65;
  static const double minLng = 1.95;
  static const double maxLng = 2.25;

  static final LatLngBounds niamey = LatLngBounds(
    southwest: const LatLng(minLat, minLng),
    northeast: const LatLng(maxLat, maxLng),
  );

  static bool contains(double lat, double lng) =>
      lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;

  static bool containsPosition(LatLng position) =>
      contains(position.latitude, position.longitude);
}
