import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/distance_format_helper.dart';
import '../../../../core/utils/driver_booking_earnings_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/widgets/driver_ride_amount_display.dart';
import '../../../../core/widgets/driver/client_reliability_badge.dart';
import '../../../../core/widgets/modern_map_widget.dart';

/// Aperçu carte d'une demande : trajet chauffeur → pickup → destination.
Future<void> showDriverPendingRequestMapSheet(
  BuildContext context, {
  required Booking booking,
  required double commissionPercent,
  required double requiredCommission,
  required Future<void> Function() onAccept,
  required Future<void> Function() onReject,
  bool isProcessing = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DriverPendingRequestMapSheet(
      booking: booking,
      commissionPercent: commissionPercent,
      requiredCommission: requiredCommission,
      onAccept: onAccept,
      onReject: onReject,
      isProcessing: isProcessing,
    ),
  );
}

class _DriverPendingRequestMapSheet extends StatefulWidget {
  const _DriverPendingRequestMapSheet({
    required this.booking,
    required this.commissionPercent,
    required this.requiredCommission,
    required this.onAccept,
    required this.onReject,
    required this.isProcessing,
  });

  final Booking booking;
  final double commissionPercent;
  final double requiredCommission;
  final Future<void> Function() onAccept;
  final Future<void> Function() onReject;
  final bool isProcessing;

  @override
  State<_DriverPendingRequestMapSheet> createState() =>
      _DriverPendingRequestMapSheetState();
}

class _DriverPendingRequestMapSheetState
    extends State<_DriverPendingRequestMapSheet> {
  Position? _driverPosition;
  List<LatLng>? _toPickupRoute;
  List<LatLng>? _pickupToDestRoute;
  double? _toPickupDistanceM;
  double? _tripDistanceM;
  bool _loadingRoute = true;

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  LatLng? _pickupLatLng() {
    final loc = widget.booking.pickupLocation;
    if (loc.isEmpty) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  LatLng? _destLatLng() {
    final loc = widget.booking.destinationLocation;
    if (loc == null || loc.isEmpty) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  Future<void> _loadRoutes() async {
    final pickup = _pickupLatLng();
    final dest = _destLatLng();
    if (pickup == null) {
      if (mounted) setState(() => _loadingRoute = false);
      return;
    }

    Position? driverPos;
    try {
      driverPos = await LocationService.getCurrentPosition();
    } catch (_) {}

    List<LatLng>? toPickup;
    List<LatLng>? pickupToDest;
    double? toPickupDist;
    double? tripDist;

    if (driverPos != null) {
      final r1 = await RouteService.calculateRoute(
        startLat: driverPos.latitude,
        startLng: driverPos.longitude,
        endLat: pickup.latitude,
        endLng: pickup.longitude,
      );
      toPickup = RouteService.latLngPolyline(r1);
      toPickupDist = (r1?['distance'] as num?)?.toDouble();
    }

    if (dest != null) {
      final stored = widget.booking.routeCoordinates;
      if (stored != null && stored.length >= 3) {
        pickupToDest = stored
            .map((c) => LatLng(c[0], c[1]))
            .toList(growable: false);
      } else {
        final r2 = await RouteService.calculateRoute(
          startLat: pickup.latitude,
          startLng: pickup.longitude,
          endLat: dest.latitude,
          endLng: dest.longitude,
        );
        pickupToDest = RouteService.latLngPolyline(r2);
        tripDist = (r2?['distance'] as num?)?.toDouble();
      }
      tripDist ??= RouteService.calculateDistance(
        pickup.latitude,
        pickup.longitude,
        dest.latitude,
        dest.longitude,
      );
    }

    if (!mounted) return;
    setState(() {
      _driverPosition = driverPos;
      _toPickupRoute = toPickup;
      _pickupToDestRoute = pickupToDest;
      _toPickupDistanceM = toPickupDist;
      _tripDistanceM = tripDist;
      _loadingRoute = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final pickup = _pickupLatLng();
    final dest = _destLatLng();
    final gross = DriverBookingEarningsHelper.grossFare(widget.booking);
    final net = DriverBookingEarningsHelper.estimatedNetEarnings(
      widget.booking,
      commissionPercent: widget.commissionPercent,
    );
    final commission = widget.requiredCommission;

    final polylines = <Polyline>[];
    if (_toPickupRoute != null && _toPickupRoute!.length >= 2) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('to_pickup'),
          points: _toPickupRoute!,
          width: 5,
          color: AppTheme.accentGold,
          geodesic: true,
        ),
      );
    }
    if (_pickupToDestRoute != null && _pickupToDestRoute!.length >= 2) {
      polylines.add(
        Polyline(
          polylineId: const PolylineId('trip'),
          points: _pickupToDestRoute!,
          width: 4,
          color: AppTheme.primaryOrange,
          geodesic: true,
          patterns: [PatternItem.dash(20), PatternItem.gap(10)],
        ),
      );
    }

    final driverLatLng = _driverPosition != null
        ? LatLng(_driverPosition!.latitude, _driverPosition!.longitude)
        : null;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.4 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(hp, 8, hp, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            RideLabelHelper.rideNameFromBooking(widget.booking),
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            'Aperçu du trajet',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: widget.isProcessing
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: 220,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(16),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ModernMapWidget(
                              pickupLocation: pickup,
                              destinationLocation: dest ?? pickup,
                              initialLat: pickup?.latitude ?? 13.5127,
                              initialLng: pickup?.longitude ?? 2.1124,
                              polylines: polylines.isNotEmpty
                                  ? polylines
                                  : null,
                              routePointsForAnimation: polylines.isEmpty
                                  ? [...?_toPickupRoute, ...?_pickupToDestRoute]
                                  : null,
                              customMarkers: driverLatLng != null
                                  ? [
                                      Marker(
                                        markerId: const MarkerId(
                                          'driver_preview',
                                        ),
                                        position: driverLatLng,
                                        icon:
                                            BitmapDescriptor.defaultMarkerWithHue(
                                              BitmapDescriptor.hueAzure,
                                            ),
                                      ),
                                    ]
                                  : null,
                              showMyLocationButton: true,
                              showZoomControls: true,
                            ),
                            if (_loadingRoute)
                              Container(
                                color: Colors.black26,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: AppTheme.accentGold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: EdgeInsets.fromLTRB(
                          hp,
                          12,
                          hp,
                          MediaQuery.paddingOf(context).bottom + 12,
                        ),
                        children: [
                          if (net != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: DriverRideAmountDisplay(
                                netAmount: net,
                                grossAmount: gross,
                                netFontSize: 22,
                              ),
                            ),
                          const SizedBox(height: 12),
                          ClientReliabilityBadge(
                            clientId: widget.booking.clientId,
                            clientName: widget.booking.clientName,
                          ),
                          const SizedBox(height: 12),
                          _addressTile(
                            Icons.my_location_rounded,
                            'Votre position',
                            _toPickupDistanceM != null
                                ? DistanceFormatHelper.formatMeters(
                                    _toPickupDistanceM!,
                                  )
                                : 'Calcul…',
                            AppTheme.accentGold,
                          ),
                          _addressTile(
                            Icons.trip_origin_rounded,
                            'Prise en charge',
                            widget.booking.pickupAddress,
                            AppTheme.primaryOrange,
                          ),
                          if (widget.booking.destinationAddress != null)
                            _addressTile(
                              Icons.flag_rounded,
                              'Destination',
                              widget.booking.destinationAddress!,
                              AppTheme.primaryGreen,
                            ),
                          if (_tripDistanceM != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Course : ${DistanceFormatHelper.formatMeters(_tripDistanceM!)}',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: AppTheme.grey600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Commission à l\'acceptation : ${commission.toStringAsFixed(0)} FCFA',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: AppTheme.grey600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: ElevatedButton.icon(
                                  onPressed: widget.isProcessing
                                      ? null
                                      : () async {
                                          await widget.onAccept();
                                          if (context.mounted) {
                                            Navigator.pop(context);
                                          }
                                        },
                                  icon: widget.isProcessing
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.check_circle_rounded),
                                  label: Text(
                                    widget.isProcessing
                                        ? 'Acceptation…'
                                        : 'Accepter la course',
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.accentGold,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              OutlinedButton.icon(
                                onPressed: widget.isProcessing
                                    ? null
                                    : () async {
                                        await widget.onReject();
                                        if (context.mounted) {
                                          Navigator.pop(context);
                                        }
                                      },
                                icon: const Icon(Icons.close_rounded, size: 20),
                                label: const Text('Refuser'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.grey600,
                                  side: BorderSide(
                                    color: isDark
                                        ? AppTheme.darkBorder
                                        : AppTheme.grey300,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                    horizontal: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _addressTile(IconData icon, String label, String value, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.grey500,
                  ),
                ),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
