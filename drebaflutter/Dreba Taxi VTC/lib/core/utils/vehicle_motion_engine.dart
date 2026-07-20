import 'dart:async';
import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Moteur de mouvement véhicule style Uber :
/// dead reckoning + lerp position/heading, clamp anti-téléportation, pause à l'arrêt.
class VehicleMotionEngine {
  LatLng? _displayPosition;
  double _displayHeading = 0;
  LatLng? _targetPosition;
  double _targetHeading = 0;
  double _speedMps = 0;
  DateTime? _lastGpsAt;
  Timer? _timer;
  void Function()? _onTick;
  int _idleFrames = 0;

  static const double _jumpClampMeters = 90;
  static const double _snapMeters = 1.2;
  static const double _idleStopAfterFrames = 40; // ~2s à 50ms

  LatLng? get displayPosition => _displayPosition;
  double get displayHeading => _displayHeading;
  double get speedKmh => _speedMps * 3.6;

  void bindOnTick(void Function() onTick) {
    _onTick = onTick;
  }

  /// Met à jour l'ancre GPS (ping sparse). [heading] ignoré si < 0.
  void onGpsUpdate(
    LatLng target, {
    double? heading,
    double? speedKmh,
  }) {
    final now = DateTime.now();
    final previous = _displayPosition ?? _targetPosition;

    if (previous != null) {
      final jump = _distanceMeters(previous, target);
      if (jump > _jumpClampMeters) {
        // Correction douce vers le nouveau fix (pas de téléportation brute).
        final t = (_jumpClampMeters / jump).clamp(0.15, 0.55);
        target = LatLng(
          _lerp(previous.latitude, target.latitude, t),
          _lerp(previous.longitude, target.longitude, t),
        );
      }
    }

    if (_displayPosition == null) {
      _displayPosition = target;
      _targetPosition = target;
    } else {
      _targetPosition = target;
    }

    if (heading != null && heading.isFinite && heading >= 0) {
      _targetHeading = _normalizeHeading(heading);
    } else if (_displayPosition != null && _targetPosition != null) {
      final d = _distanceMeters(_displayPosition!, _targetPosition!);
      if (d > 2) {
        _targetHeading = _bearing(_displayPosition!, _targetPosition!);
      }
    }

    if (speedKmh != null && speedKmh.isFinite && speedKmh >= 0) {
      _speedMps = speedKmh / 3.6;
    } else if (previous != null && _lastGpsAt != null) {
      final dt = now.difference(_lastGpsAt!).inMilliseconds / 1000.0;
      if (dt > 0.2 && dt < 20) {
        final d = _distanceMeters(previous, target);
        _speedMps = (d / dt).clamp(0, 40);
      }
    }
    _lastGpsAt = now;
    _idleFrames = 0;
    _ensureTimer();
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  void _ensureTimer() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _tickFrame();
    });
  }

  void _tickFrame() {
    final target = _targetPosition;
    if (target == null || _displayPosition == null) return;

    // Dead reckoning léger le long du heading si encore en mouvement.
    var predicted = target;
    if (_speedMps > 1.2) {
      final dt = 0.05;
      final dist = _speedMps * dt * 0.55; // freiné pour rester derrière le ping
      predicted = _offsetMeters(target, _targetHeading, dist);
    }

    final current = _displayPosition!;
    final remaining = _distanceMeters(current, predicted);
    // Facteur adaptatif : plus proche = plus rapide pour coller au ping.
    final t = remaining > 40 ? 0.12 : (remaining > 12 ? 0.18 : 0.28);
    final lat = _lerp(current.latitude, predicted.latitude, t);
    final lng = _lerp(current.longitude, predicted.longitude, t);
    _displayPosition = LatLng(lat, lng);

    final delta = _shortestHeadingDelta(_displayHeading, _targetHeading);
    _displayHeading = _normalizeHeading(_displayHeading + delta * 0.22);

    _onTick?.call();

    if (remaining < _snapMeters && delta.abs() < 0.8) {
      _displayPosition = target;
      _displayHeading = _targetHeading;
      _idleFrames++;
      if (_idleFrames >= _idleStopAfterFrames && _speedMps < 0.8) {
        _timer?.cancel();
        _timer = null;
      }
    } else {
      _idleFrames = 0;
    }
  }

  static LatLng _offsetMeters(LatLng origin, double headingDeg, double meters) {
    if (meters.abs() < 0.05) return origin;
    const earth = 6371000.0;
    final brng = headingDeg * math.pi / 180;
    final lat1 = origin.latitude * math.pi / 180;
    final lng1 = origin.longitude * math.pi / 180;
    final ang = meters / earth;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(ang) +
          math.cos(lat1) * math.sin(ang) * math.cos(brng),
    );
    final lng2 = lng1 +
        math.atan2(
          math.sin(brng) * math.sin(ang) * math.cos(lat1),
          math.cos(ang) - math.sin(lat1) * math.sin(lat2),
        );
    return LatLng(lat2 * 180 / math.pi, lng2 * 180 / math.pi);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double _normalizeHeading(double h) {
    var v = h % 360;
    if (v < 0) v += 360;
    return v;
  }

  static double _shortestHeadingDelta(double from, double to) {
    var delta = to - from;
    while (delta > 180) delta -= 360;
    while (delta < -180) delta += 360;
    return delta;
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

  static double _bearing(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final dLng = (to.longitude - from.longitude) * math.pi / 180;
    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return _normalizeHeading(math.atan2(y, x) * 180 / math.pi);
  }
}
