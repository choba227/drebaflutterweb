import 'dart:async';
import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Lissage position + rotation cap du marqueur chauffeur (sensation live).
class DriverMarkerAnimator {
  LatLng? _displayPosition;
  double _displayHeading = 0;
  LatLng? _targetPosition;
  double _targetHeading = 0;
  Timer? _timer;
  void Function()? _onTick;

  LatLng? get displayPosition => _displayPosition;
  double get displayHeading => _displayHeading;

  void bindOnTick(void Function() onTick) {
    _onTick = onTick;
  }

  void onGpsUpdate(LatLng target, {double? heading}) {
    if (_displayPosition == null) {
      _displayPosition = target;
      _targetPosition = target;
    } else {
      _targetPosition = target;
    }
    if (heading != null && heading.isFinite) {
      _targetHeading = _normalizeHeading(heading);
    } else if (_displayPosition != null && _targetPosition != null) {
      _targetHeading = _bearing(_displayPosition!, _targetPosition!);
    }
    _ensureTimer();
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  void _ensureTimer() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final target = _targetPosition;
      if (target == null) return;

      final current = _displayPosition ?? target;
      final lat = _lerp(current.latitude, target.latitude, 0.18);
      final lng = _lerp(current.longitude, target.longitude, 0.18);
      _displayPosition = LatLng(lat, lng);

      final delta = _shortestHeadingDelta(_displayHeading, _targetHeading);
      _displayHeading = _normalizeHeading(_displayHeading + delta * 0.2);

      _onTick?.call();

      if (_distanceMeters(current, target) < 1.5 &&
          delta.abs() < 0.5 &&
          _timer != null) {
        _displayPosition = target;
        _displayHeading = _targetHeading;
      }
    });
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
