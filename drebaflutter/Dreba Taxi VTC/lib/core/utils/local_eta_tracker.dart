import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../services/route_service.dart';

/// ETA fluide entre deux appels API : décompte + ratio distance + hystérésis.
class LocalEtaTracker {
  int? _baselineSeconds;
  double? _baselineDistanceKm;
  DateTime? _baselineAt;
  int? _stableMinutes;
  DateTime? _pendingMinutesSince;
  int? _pendingMinutes;

  void applyApiReading({
    required int etaSeconds,
    required double distanceKm,
  }) {
    if (etaSeconds <= 0 || distanceKm <= 0) return;
    _baselineSeconds = etaSeconds;
    _baselineDistanceKm = distanceKm;
    _baselineAt = DateTime.now();
    // Recalage API : accepter la nouvelle minute immédiatement.
    _stableMinutes = (etaSeconds / 60).ceil().clamp(1, 999);
    _pendingMinutes = null;
    _pendingMinutesSince = null;
  }

  void reset() {
    _baselineSeconds = null;
    _baselineDistanceKm = null;
    _baselineAt = null;
    _stableMinutes = null;
    _pendingMinutes = null;
    _pendingMinutesSince = null;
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

    final rawMinutes = (etaSeconds / 60).ceil().clamp(1, 999);
    final smoothed = _applyHysteresis(rawMinutes);
    return (minutes: smoothed, distanceKm: distanceKm);
  }

  /// N'affiche une nouvelle minute que si elle est stable ~3 s (anti-flicker).
  int _applyHysteresis(int rawMinutes) {
    final current = _stableMinutes ?? rawMinutes;
    if (rawMinutes == current) {
      _pendingMinutes = null;
      _pendingMinutesSince = null;
      _stableMinutes = current;
      return current;
    }

    // Descente immédiate d'au plus 1 minute (ressenti naturel).
    if (rawMinutes == current - 1) {
      _stableMinutes = rawMinutes;
      _pendingMinutes = null;
      _pendingMinutesSince = null;
      return rawMinutes;
    }

    final now = DateTime.now();
    if (_pendingMinutes != rawMinutes) {
      _pendingMinutes = rawMinutes;
      _pendingMinutesSince = now;
      return current;
    }
    if (_pendingMinutesSince != null &&
        now.difference(_pendingMinutesSince!) >= const Duration(seconds: 3)) {
      _stableMinutes = rawMinutes;
      _pendingMinutes = null;
      _pendingMinutesSince = null;
      return rawMinutes;
    }
    return current;
  }
}
