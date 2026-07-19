import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../../core/widgets/modern_map_widget.dart';

/// Section carte plein écran (sous status bar) pour la course en cours.
///
/// Délègue à [ModernMapWidget] sans calque opaque par-dessus, pour éviter
/// les problèmes d'affichage Google Maps (notamment sur le web).
class RideMapSection extends StatelessWidget {
  const RideMapSection({
    super.key,
    this.pickupLocation,
    this.destinationLocation,
    this.stops,
    this.polylines,
    this.routePointsForAnimation,
    this.customMarkers,
    this.gesturesEnabled = true,
  });

  final LatLng? pickupLocation;
  final LatLng? destinationLocation;
  final List<LatLng>? stops;
  final List<Polyline>? polylines;
  final List<LatLng>? routePointsForAnimation;
  final List<Marker>? customMarkers;

  /// Désactiver pan/zoom quand le sheet bas est ouvert (évite les fuites de gestes).
  final bool gesturesEnabled;

  @override
  Widget build(BuildContext context) {
    return ModernMapWidget(
      pickupLocation: pickupLocation,
      destinationLocation: destinationLocation,
      stops: stops,
      polylines: polylines,
      routePointsForAnimation: routePointsForAnimation,
      customMarkers: customMarkers,
      // Même config que l'ancien écran course (carte visible + gestes).
      showMyLocationButton: true,
      showZoomControls: false,
      scrollGesturesEnabled: gesturesEnabled,
      zoomGesturesEnabled: gesturesEnabled,
    );
  }
}
