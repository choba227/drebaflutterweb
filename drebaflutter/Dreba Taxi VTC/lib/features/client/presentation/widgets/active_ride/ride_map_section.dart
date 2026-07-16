import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../../core/widgets/modern_map_widget.dart';
import 'active_ride_tokens.dart';

/// Section carte plein écran (sous status bar) pour la course en cours.
class RideMapSection extends StatelessWidget {
  const RideMapSection({
    super.key,
    this.pickupLocation,
    this.destinationLocation,
    this.stops,
    this.polylines,
    this.routePointsForAnimation,
    this.customMarkers,
  });

  final LatLng? pickupLocation;
  final LatLng? destinationLocation;
  final List<LatLng>? stops;
  final List<Polyline>? polylines;
  final List<LatLng>? routePointsForAnimation;
  final List<Marker>? customMarkers;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ActiveRideTokens.scaffoldBg,
      child: ModernMapWidget(
        pickupLocation: pickupLocation,
        destinationLocation: destinationLocation,
        stops: stops,
        polylines: polylines,
        routePointsForAnimation: routePointsForAnimation,
        customMarkers: customMarkers,
        showMyLocationButton: false,
        showZoomControls: false,
      ),
    );
  }
}
