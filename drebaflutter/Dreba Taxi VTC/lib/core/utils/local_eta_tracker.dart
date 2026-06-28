import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../services/route_service.dart';

/// ETA fluide entre deux appels API : décompte + ratio distance locale.
class LocalEtaTracker {
  int? _baselineSeconds;
  double? _baselineDistanceKm;
  DateTime? _baselineAt;

  void applyApiReading({
    required int etaSeconds,
    required double distanceKm,
  }) {
    if (etaSeconds <= 0 || distanceKm <= 0) return;
    _baselineSeconds = etaSeconds;
    _baselineDistanceKm = distanceKm;
    _baselineAt = DateTime.now();
  }

  void reset() {
    _baselineSeconds = null;
    _baselineDistanceKm = null;
    _baselineAt = null;
  }

  bool get hasBaseline => _baselineSeconds != null && _baselineAt != null;

  ({int? minutes, double? distanceKm}) tick({
    required LatLng? driver,
    required LatLng destination,
  }) {
    if (!hasBaseline) return (minutes: null, distanceKm: null);

    final elapsed = DateTime.now().difference(_baselineAt!).inSeconds;
    var etaSeconds = (_baselineSeconds! - elapsed).clamp(1, 999 * 60);

    double? distanceKm;
    if (driver != null) {
      distanceKm = RouteService.calculateDistance(
            driver.latitude,
            driver.longitude,
            destination.latitude,
            destination.longitude,
          ) /
          1000;
      final baselineKm = _baselineDistanceKm;
      if (baselineKm != null && baselineKm > 0.05) {
        final ratio = (distanceKm / baselineKm).clamp(0.05, 3.0);
        etaSeconds = (etaSeconds * ratio).round().clamp(1, 999 * 60);
      }
    } else {
      distanceKm = _baselineDistanceKm;
    }

    return (
      minutes: (etaSeconds / 60).ceil().clamp(1, 999),
      distanceKm: distanceKm,
    );
  }
}
