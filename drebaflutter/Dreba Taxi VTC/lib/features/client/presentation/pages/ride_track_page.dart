import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/ride_sharing_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/booking_navigation_helper.dart';
import '../../../../core/utils/booking_route_guard.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/widgets/ride_phase_status_banner.dart';

/// Suivi public d'une course via lien partagé (tiers / proche).
/// Accès avec code de partage valide, sans session client obligatoire.
class RideTrackPage extends StatefulWidget {
  const RideTrackPage({
    super.key,
    required this.bookingId,
    this.shareCode,
  });

  final String bookingId;
  final String? shareCode;

  @override
  State<RideTrackPage> createState() => _RideTrackPageState();
}

class _RideTrackPageState extends State<RideTrackPage> {
  final _firestore = FirestoreService();
  final _rideSharing = RideSharingService();

  StreamSubscription<Booking?>? _bookingSub;
  Booking? _booking;
  bool _accessGranted = false;
  bool _accessChecked = false;
  String? _accessError;

  @override
  void initState() {
    super.initState();
    unawaited(_verifyAccess());
    DriverIconHelper.preloadMapIcons();
    MapUberStyleHelper.preload();
  }

  Future<void> _verifyAccess() async {
    final code = widget.shareCode?.trim().toUpperCase();
    if (code != null && code.isNotEmpty) {
      final share = await _rideSharing.getShareByCode(code);
      if (share != null &&
          (share['bookingId'] as String?) == widget.bookingId) {
        if (!mounted) return;
        setState(() {
          _accessGranted = true;
          _accessChecked = true;
        });
        _startBookingStream();
        return;
      }
      if (!mounted) return;
      setState(() {
        _accessGranted = false;
        _accessChecked = true;
        _accessError = 'Code de suivi invalide ou expiré.';
      });
      return;
    }

    final booking = await _firestore.getBooking(widget.bookingId);
    if (booking == null) {
      if (!mounted) return;
      setState(() {
        _accessChecked = true;
        _accessError = 'Course introuvable.';
      });
      return;
    }

    final clientPhone = await SessionService.getClientPhoneE164();
    final clientId = await SessionService.getClientId();
    if (await SessionService.hasClientSession() &&
        BookingRouteGuard.clientOwnsBooking(
          booking,
          clientPhone,
          clientId,
        )) {
      if (!mounted) return;
      final route = BookingNavigationHelper.clientRouteForBooking(booking);
      if (route != null) {
        context.go(route);
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _accessChecked = true;
      _accessError =
          'Entrez le code reçu par SMS pour suivre cette course en direct.';
    });
  }

  void _startBookingStream() {
    _bookingSub?.cancel();
    _bookingSub = _firestore.watchBooking(widget.bookingId).listen((booking) {
      if (!mounted) return;
      setState(() => _booking = booking);
      if (booking != null &&
          (booking.status == 'completed' || booking.status == 'cancelled')) {
        _bookingSub?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _bookingSub?.cancel();
    super.dispose();
  }

  LatLng? _pickupLatLng(Booking b) {
    final loc = b.pickupLocation;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'];
    if (lat == null || lng == null) return null;
    return LatLng((lat as num).toDouble(), (lng as num).toDouble());
  }

  LatLng? _destLatLng(Booking b) {
    final loc = b.destinationLocation;
    if (loc == null) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'];
    if (lat == null || lng == null) return null;
    return LatLng((lat as num).toDouble(), (lng as num).toDouble());
  }

  LatLng? _driverLatLng(Booking b) {
    final loc = b.driverLocation;
    if (loc == null) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'];
    if (lat == null || lng == null) return null;
    return LatLng((lat as num).toDouble(), (lng as num).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    if (!_accessChecked) {
      return const Scaffold(
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (!_accessGranted) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Suivi de course'),
          backgroundColor: AppTheme.primaryGreen,
          foregroundColor: Colors.white,
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.link_off, size: 56, color: AppTheme.errorRed),
              const SizedBox(height: 16),
              Text(
                _accessError ?? 'Accès refusé',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 16),
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () => AppNavigationHelper.exitToWelcomeChoice(context),
                child: const Text('Retour à l\'accueil'),
              ),
            ],
          ),
        ),
      );
    }

    final booking = _booking;
    final pickup = booking != null ? _pickupLatLng(booking) : null;
    final dest = booking != null ? _destLatLng(booking) : null;
    final driver = booking != null ? _driverLatLng(booking) : null;
    final center = driver ?? pickup ?? const LatLng(13.5127, 2.1124);

    final markers = <Marker>{};
    if (pickup != null) {
      markers.add(Marker(
        markerId: const MarkerId('pickup'),
        position: pickup,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ));
    }
    if (dest != null) {
      markers.add(Marker(
        markerId: const MarkerId('dest'),
        position: dest,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ));
    }
    if (driver != null) {
      markers.add(Marker(
        markerId: const MarkerId('driver'),
        position: driver,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ));
    }

    final rideStatus = booking?.rideStatus ?? 'driver_approaching';
    final isFinished = booking?.status == 'completed' ||
        booking?.status == 'cancelled';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isFinished ? 'Course terminée' : 'Suivi en direct',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: AppTheme.primaryGreen,
        foregroundColor: Colors.white,
      ),
      body: booking == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ModernMapWidget(
                    initialLat: center.latitude,
                    initialLng: center.longitude,
                    pickupLocation: pickup,
                    destinationLocation: dest,
                    customMarkers: markers.isEmpty ? null : markers.toList(),
                    showMyLocationButton: false,
                    scrollGesturesEnabled: true,
                    zoomGesturesEnabled: true,
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 12,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RidePhaseStatusBanner(
                        rideStatus: rideStatus,
                      ),
                      const SizedBox(height: 12),
                      _addressRow(
                        Icons.trip_origin,
                        'Départ',
                        booking.pickupAddress,
                      ),
                      if (booking.destinationAddress != null)
                        _addressRow(
                          Icons.flag,
                          'Destination',
                          booking.destinationAddress!,
                        ),
                      if (booking.driverName != null &&
                          booking.driverName!.isNotEmpty)
                        _addressRow(
                          Icons.local_taxi,
                          'Chauffeur',
                          booking.driverName!,
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _addressRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primaryGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
