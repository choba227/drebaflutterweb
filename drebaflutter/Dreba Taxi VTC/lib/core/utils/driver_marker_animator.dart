import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'vehicle_motion_engine.dart';

/// Compatibilité : délègue au [VehicleMotionEngine] (lissage Uber).
class DriverMarkerAnimator {
  final VehicleMotionEngine _engine = VehicleMotionEngine();

  LatLng? get displayPosition => _engine.displayPosition;
  double get displayHeading => _engine.displayHeading;

  void bindOnTick(void Function() onTick) => _engine.bindOnTick(onTick);

  void onGpsUpdate(
    LatLng target, {
    double? heading,
    double? speedKmh,
  }) {
    _engine.onGpsUpdate(target, heading: heading, speedKmh: speedKmh);
  }

  void dispose() => _engine.dispose();
}
