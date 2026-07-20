import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Helpers progression d'itinéraire (trim du trajet déjà parcouru).
class RouteProgressHelper {
  RouteProgressHelper._();

  /// Retourne la portion restante de [route] à partir de [vehicle].
  /// Si le véhicule est trop loin du tracé, renvoie la route intacte.
  static List<LatLng> remainingPolyline(
    List<LatLng> route,
    LatLng vehicle, {
    double maxSnapMeters = 70,
  }) {
    if (route.length < 2) return route;

    var bestIdx = 0;
    var bestDist = double.infinity;
    LatLng? bestProjection;

    for (var i = 0; i < route.length - 1; i++) {
      final proj = _projectOnSegment(vehicle, route[i], route[i + 1]);
      final d = _distanceMeters(vehicle, proj.point);
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
        bestProjection = proj.point;
      }
    }

    if (bestDist > maxSnapMeters || bestProjection == null) {
      return route;
    }

    final remaining = <LatLng>[bestProjection];
    for (var i = bestIdx + 1; i < route.length; i++) {
      remaining.add(route[i]);
    }
    // Fin de parcours : ne pas ré-étendre à la route complète (flash).
    if (remaining.length < 2) {
      return [bestProjection, route.last];
    }
    return remaining;
  }

  static ({LatLng point, double t}) _projectOnSegment(
    LatLng p,
    LatLng a,
    LatLng b,
  ) {
    final ax = a.longitude;
    final ay = a.latitude;
    final bx = b.longitude;
    final by = b.latitude;
    final px = p.longitude;
    final py = p.latitude;
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    if (len2 < 1e-14) {
      return (point: a, t: 0);
    }
    var t = ((px - ax) * dx + (py - ay) * dy) / len2;
    t = t.clamp(0.0, 1.0);
    return (
      point: LatLng(ay + dy * t, ax + dx * t),
      t: t,
    );
  }

  static double _distanceMeters(LatLng a, LatLng b) {
    const earth = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final lat1 = a.latitude * math.pi / 180;
    final lat2 = b.latitude * math.pi / 180;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return earth * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }
}
