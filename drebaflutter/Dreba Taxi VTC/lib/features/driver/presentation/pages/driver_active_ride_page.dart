import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/ride_completion_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/services/security_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/booking_estimate_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/services/dreba_navigation_service.dart';
import '../../../../core/widgets/driver/navigation_app_picker_sheet.dart';
import 'driver_in_app_navigation_page.dart';
import '../../../../core/widgets/ride_phase_status_banner.dart';
import '../../../../core/widgets/ride_timeline_stepper.dart';
import '../../../../core/widgets/ride_chat_sheet.dart';
import '../../../../core/widgets/ride_chat_fab.dart';
import '../../../../core/widgets/ride_chat_in_app_listener.dart';
import '../../../../core/widgets/driver/client_reliability_badge.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/widgets/ride_contact_card.dart';
import '../../../reservation/presentation/widgets/cancel_booking_dialog.dart';

/// Seuils de distance pour les boutons (en mètres).
const double _kNearPickupMeters =
    50.0; // "Je suis arrivé" actif à 50 m du pickup
const double _kNearDestinationMeters =
    50.0; // "Terminer" / "Arrivé à destination" à 50 m

/// Page de course active côté chauffeur : itinéraire (médiane), guidage, boutons cohérents.
/// - Phase driver_approaching : itinéraire chauffeur → pickup ; bouton "Je suis là" quand proche du pickup.
/// - Phase en_route : itinéraire vers destination ; bouton "Terminer" quand à ≤50 m de la destination.
class DriverActiveRidePage extends StatefulWidget {
  final String bookingId;

  const DriverActiveRidePage({super.key, required this.bookingId});

  @override
  State<DriverActiveRidePage> createState() => _DriverActiveRidePageState();
}

class _DriverActiveRidePageState extends State<DriverActiveRidePage> {
  final FirestoreService _firestore = FirestoreService();
  final SecurityService _securityService = SecurityService();
  StreamSubscription<Booking?>? _bookingSubscription;
  Booking? _booking;
  Client? _clientDetails;
  String? _clientDetailsId;
  final ValueNotifier<Position?> _driverPositionNotifier =
      ValueNotifier<Position?>(null);
  bool _isUpdating = false;
  bool _isCancelling = false;
  Timer? _locationTimer;
  bool _isDisposed = false;
  int _chatUnreadCount = 0;
  bool _chatSheetOpen = false;
  RideChatInAppListener? _chatListener;
  bool _topBannersCollapsed = false;
  bool _actionPanelCollapsed = false;
  Timer? _autoCollapseTopBannersTimer;

  /// Points de la route pour la médiane (évite recalcul à chaque frame).
  List<LatLng>? _routePoints;

  /// Durée et distance de la dernière route calculée (pour affichage ETA).
  double? _lastRouteDurationSeconds;
  double? _lastRouteDistanceMeters;

  /// Proposition d'ouverture de la navigation affichée une seule fois par course.
  bool _navOfferShown = false;

  /// Throttle: recalcul itinéraire max toutes les 25 s (évite plantages/lag).
  DateTime? _lastRouteUpdate;
  static const Duration _routeUpdateThrottle = Duration(seconds: 25);

  /// Évite mises à jour Firestore si déplacement < 15 m (réduit charge).
  Position? _lastWrittenPosition;

  /// Throttle setState : évite rebuild à chaque écriture position (réduit lag/plantage).
  DateTime? _lastBookingSetState;
  static const Duration _bookingSetStateThrottle = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    DriverIconHelper.preloadMapIcons().then((_) {
      if (!_isDisposed && mounted) setState(() {});
    });
    _loadDriverPosition();
    _bookingSubscription = _firestore.watchBooking(widget.bookingId).listen((
      b,
    ) {
      if (_isDisposed || !mounted) return;
      final prevStatus = _booking?.rideStatus;
      final newStatus = b?.rideStatus ?? 'driver_approaching';
      final statusChanged = prevStatus != newStatus;
      _booking = b;
      final shouldRebuild =
          statusChanged ||
          _booking == null ||
          _lastBookingSetState == null ||
          DateTime.now().difference(_lastBookingSetState!) >
              _bookingSetStateThrottle;
      if (shouldRebuild) {
        _lastBookingSetState = DateTime.now();
        setState(() {});
      }
      final shouldUpdateRoute =
          statusChanged ||
          (_lastRouteUpdate == null ||
              DateTime.now().difference(_lastRouteUpdate!) >
                  _routeUpdateThrottle);
      if (shouldUpdateRoute) {
        _lastRouteUpdate = DateTime.now();
        _updateRoute();
      }
      final clientId = _clientIdFromBooking(b);
      if (clientId != null && clientId != _clientDetailsId) {
        Future.microtask(() => _loadClientDetails(clientId));
      }
    });
    _locationTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_isDisposed) _updateDriverLocation();
    });
    _chatListener = RideChatInAppListener(
      firestore: _firestore,
      bookingId: widget.bookingId,
      ownRole: 'driver',
      isChatOpen: () => _chatSheetOpen,
      onUnreadChanged: (delta) {
        if (!mounted) return;
        setState(() => _chatUnreadCount += delta);
      },
    )..start();
    _scheduleTopBannersAutoCollapse();
  }

  void _scheduleTopBannersAutoCollapse() {
    _autoCollapseTopBannersTimer?.cancel();
    _autoCollapseTopBannersTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || _topBannersCollapsed) return;
      setState(() => _topBannersCollapsed = true);
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _bookingSubscription?.cancel();
    _bookingSubscription = null;
    _locationTimer?.cancel();
    _locationTimer = null;
    _autoCollapseTopBannersTimer?.cancel();
    _autoCollapseTopBannersTimer = null;
    _chatListener?.dispose();
    _chatListener = null;
    _driverPositionNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadDriverPosition() async {
    try {
      final pos = await LocationService.getCurrentPosition();
      if (_isDisposed || !mounted) return;
      _driverPositionNotifier.value = pos;
      _updateRoute();
    } catch (_) {}
  }

  /// clientId pour Firestore (doc id clients) : souvent le téléphone 8 chiffres.
  String? _clientIdFromBooking(Booking? b) {
    if (b == null) return null;
    final id = b.clientId?.trim();
    if (id != null && id.isNotEmpty) return id;
    final digits = b.clientPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
    final local = digits.replaceFirst(RegExp(r'^\+?227'), '');
    if (local.length >= 8) return local.substring(local.length - 8);
    return digits.length >= 8 ? digits : null;
  }

  Future<void> _loadClientDetails(String clientId) async {
    if (clientId == _clientDetailsId) return;
    try {
      final client = await _firestore.getClient(clientId);
      if (_isDisposed || !mounted) return;
      setState(() {
        _clientDetails = client;
        _clientDetailsId = clientId;
      });
    } catch (_) {}
  }

  Future<void> _updateDriverLocation() async {
    if (_isDisposed || _booking == null) return;
    try {
      final pos = await LocationService.getCurrentPosition();
      if (_isDisposed ||
          !mounted ||
          pos == null ||
          _booking?.driverId == null) {
        return;
      }
      final distM = _lastWrittenPosition != null
          ? RouteService.calculateDistance(
              _lastWrittenPosition!.latitude,
              _lastWrittenPosition!.longitude,
              pos.latitude,
              pos.longitude,
            )
          : 999.0;
      if (distM >= 15) {
        _lastWrittenPosition = pos;
        await _firestore.updateDriverLocationOnBooking(
          bookingId: widget.bookingId,
          lat: pos.latitude,
          lng: pos.longitude,
          heading: pos.heading,
          speedKmh: pos.speed >= 0 ? pos.speed * 3.6 : null,
        );
      }
      if (_isDisposed || !mounted) return;
      _driverPositionNotifier.value = pos;
      if (DateTime.now().difference(_lastRouteUpdate ?? DateTime(0)) >
          _routeUpdateThrottle) {
        _lastRouteUpdate = DateTime.now();
        _updateRoute();
      }
    } catch (_) {}
  }

  /// Recalcule l’itinéraire (chauffeur→pickup ou pickup→destination) sans forcer un rebuild global.
  Future<void> _updateRoute() async {
    if (_isDisposed) return;
    final booking = _booking;
    final status = booking?.rideStatus ?? 'driver_approaching';
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    final pos = _driverPositionNotifier.value;

    if (pickup == null) return;

    List<LatLng>? points;

    if (status == 'driver_approaching' || status.isEmpty) {
      if (pos != null) {
        final result = await RouteService.calculateRoute(
          startLat: pos.latitude,
          startLng: pos.longitude,
          endLat: pickup.latitude,
          endLng: pickup.longitude,
        );
        final googlePoints = RouteService.latLngPolyline(result);
        if (googlePoints != null) {
          points = googlePoints;
        }
        if (result != null && !_isDisposed && mounted) {
          final dur = (result['duration'] as num?)?.toDouble();
          final dist = (result['distance'] as num?)?.toDouble();
          setState(() {
            _lastRouteDurationSeconds = dur;
            _lastRouteDistanceMeters = dist;
          });
        }
      }
    } else {
      final from = pickup;
      final to = dest ?? pickup;
      if (from != to) {
        final coords = booking?.routeCoordinates;
        if (coords != null && coords.length >= 2) {
          points = coords.map((c) => LatLng(c[0], c[1])).toList();
        }
        if (points == null) {
          final result = await RouteService.calculateRoute(
            startLat: from.latitude,
            startLng: from.longitude,
            endLat: to.latitude,
            endLng: to.longitude,
          );
          final googlePoints = RouteService.latLngPolyline(result);
          if (googlePoints != null) {
            points = googlePoints;
          }
        }
      }
      if (status == 'en_route' || status == 'departed') {
        final to = dest ?? pickup;
        if (pos != null) {
          final etaResult = await RouteService.calculateRoute(
            startLat: pos.latitude,
            startLng: pos.longitude,
            endLat: to.latitude,
            endLng: to.longitude,
          );
          if (etaResult != null && !_isDisposed && mounted) {
            final dur = (etaResult['duration'] as num?)?.toDouble();
            final dist = (etaResult['distance'] as num?)?.toDouble();
            setState(() {
              _lastRouteDurationSeconds = dur;
              _lastRouteDistanceMeters = dist;
            });
          }
        } else if (!_isDisposed && mounted) {
          setState(() {
            _lastRouteDurationSeconds = null;
            _lastRouteDistanceMeters = null;
          });
        }
      }
    }

    if (!_isDisposed && mounted) setState(() => _routePoints = points);
  }

  LatLng? _getPickupLatLng() {
    final loc = _booking?.pickupLocation;
    if (loc == null || loc.isEmpty) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  LatLng? _getDestLatLng() {
    final loc = _booking?.destinationLocation;
    if (loc == null || loc.isEmpty) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  LatLng? _getNextNavigationTarget() {
    final status = _booking?.rideStatus ?? 'driver_approaching';
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    final stops = _booking?.stops;

    if (status == 'driver_approaching' || status.isEmpty) return pickup;
    if (_isAtPickupPhase(status) || status == 'departed') {
      if (stops != null && stops.isNotEmpty) {
        final firstStop = stops.first;
        final loc = firstStop['location'] ?? firstStop;
        final lat = loc['lat'] ?? loc['latitude'];
        final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
        if (lat != null && lng != null) {
          return LatLng(
            (lat is num) ? lat.toDouble() : 0,
            (lng is num) ? lng.toDouble() : 0,
          );
        }
      }
      return dest;
    }
    if (status == 'en_route') return dest;
    return dest ?? pickup;
  }

  Future<void> _openNavigation(LatLng target) async {
    final pos = _driverPositionNotifier.value;
    final origin = pos != null
        ? LatLng(pos.latitude, pos.longitude)
        : _getPickupLatLng();
    if (!mounted || _isDisposed) return;

    if (DrebaNavigationService.isPlatformSupported) {
      final label = _navigationLabelForTarget(target);
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DriverInAppNavigationPage(
            target: target,
            destinationLabel: label,
            bookingId: widget.bookingId,
            origin: origin,
          ),
          fullscreenDialog: true,
        ),
      );
      return;
    }

    if (DrebaNavigationService.allowsExternalNavigationFallback) {
      await showExternalNavigationPicker(
        context,
        target: target,
        origin: origin,
      );
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Navigation intégrée indisponible sur cet appareil.'),
        ),
      );
    }
  }

  Future<void> _openExternalNavigation(LatLng target) async {
    if (!DrebaNavigationService.allowsExternalNavigationFallback) return;
    final pos = _driverPositionNotifier.value;
    final origin = pos != null
        ? LatLng(pos.latitude, pos.longitude)
        : _getPickupLatLng();
    if (!mounted || _isDisposed) return;
    await showExternalNavigationPicker(context, target: target, origin: origin);
  }

  String _navigationLabelForTarget(LatLng target) {
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    if (pickup != null &&
        (pickup.latitude - target.latitude).abs() < 0.0001 &&
        (pickup.longitude - target.longitude).abs() < 0.0001) {
      final rawAddress = _booking?.pickupAddress;
      final address = rawAddress?.trim();
      return (address != null && address.isNotEmpty)
          ? address
          : 'Point de prise en charge';
    }
    if (dest != null &&
        (dest.latitude - target.latitude).abs() < 0.0001 &&
        (dest.longitude - target.longitude).abs() < 0.0001) {
      final rawAddress = _booking?.destinationAddress;
      final address = rawAddress?.trim();
      return (address != null && address.isNotEmpty) ? address : 'Destination';
    }
    return 'Destination';
  }

  void _showNavOfferDialog(LatLng target) {
    final useInApp = DrebaNavigationService.isPlatformSupported;
    final allowExternal =
        DrebaNavigationService.allowsExternalNavigationFallback;
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Navigation'),
        content: Text(
          useInApp
              ? 'Lancer la navigation intégrée vers le point de prise en charge ?'
              : 'Ouvrir la navigation vers le point de prise en charge ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Non'),
          ),
          if (useInApp && allowExternal)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx, false);
                _openExternalNavigation(target);
              },
              child: const Text('Maps / Waze'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentGold),
            child: Text(useInApp ? 'Oui, naviguer' : 'Oui, ouvrir'),
          ),
        ],
      ),
    ).then((open) {
      if (open == true && mounted && !_isDisposed) _openNavigation(target);
    });
  }

  Future<void> _openRideChat() async {
    final booking = _booking;
    if (booking == null || !mounted) return;
    final sessionDriverId = await SessionService.getDriverId();
    final sessionDriverName = await SessionService.getDriverName();
    final sessionDriverPhone = await SessionService.getDriverPhoneE164();

    final senderId =
        (sessionDriverId != null && sessionDriverId.trim().isNotEmpty)
        ? sessionDriverId.trim()
        : (booking.driverId ?? 'driver_unknown');
    final bookingDriverName = booking.driverName?.trim();
    final senderName =
        (sessionDriverName != null && sessionDriverName.trim().isNotEmpty)
        ? sessionDriverName.trim()
        : ((bookingDriverName != null && bookingDriverName.isNotEmpty)
              ? bookingDriverName
              : 'Chauffeur');
    final bookingClientName = booking.clientName?.trim();
    final counterpart = (_clientDetails?.fullName.trim().isNotEmpty == true)
        ? _clientDetails!.fullName.trim()
        : ((bookingClientName != null && bookingClientName.isNotEmpty)
              ? bookingClientName
              : 'Client');

    if (!mounted) return;
    setState(() {
      _chatSheetOpen = true;
      _chatUnreadCount = 0;
    });
    await showRideChatSheet(
      context: context,
      bookingId: widget.bookingId,
      currentUser: RideChatIdentity(
        role: 'driver',
        id: senderId,
        name: senderName,
        phone: sessionDriverPhone ?? booking.driverPhone,
      ),
      counterpartName: counterpart,
    );
    if (mounted) setState(() => _chatSheetOpen = false);
  }

  Future<void> _publishArrivalInRideChat() async {
    final booking = _booking;
    if (booking == null) return;
    final sessionDriverId = await SessionService.getDriverId();
    final sessionDriverName = await SessionService.getDriverName();
    final sessionDriverPhone = await SessionService.getDriverPhoneE164();
    final bookingDriverName = booking.driverName?.trim();

    final senderId =
        (sessionDriverId != null && sessionDriverId.trim().isNotEmpty)
        ? sessionDriverId.trim()
        : (booking.driverId ?? 'driver_unknown');
    final senderName =
        (sessionDriverName != null && sessionDriverName.trim().isNotEmpty)
        ? sessionDriverName.trim()
        : ((bookingDriverName != null && bookingDriverName.isNotEmpty)
              ? bookingDriverName
              : 'Chauffeur');

    await _firestore.sendRideChatMessage(
      bookingId: widget.bookingId,
      senderRole: 'driver',
      senderId: senderId,
      senderName: senderName,
      senderPhone: sessionDriverPhone ?? booking.driverPhone,
      text: 'Je suis arrivé au point de prise en charge.',
    );
  }

  Future<void> _onSOS() async {
    if (_booking == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SOS — Urgence'),
        content: const Text(
          'Envoyer une alerte SOS à l\'administration Dréba avec votre position et le détail de la course ?\n\nEn cas de danger immédiat, appelez le 17.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            child: const Text('Envoyer SOS'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final position = await LocationService.getCurrentPosition();
      if (position == null) throw Exception('Position indisponible');
      final driverId =
          _booking!.driverId ??
          (await SessionService.getDriverId())?.trim() ??
          '';
      if (driverId.isEmpty) throw Exception('Chauffeur non identifié');

      await _securityService.triggerSOS(
        bookingId: widget.bookingId,
        triggeredBy: 'driver',
        actorId: driverId,
        clientId: _booking!.clientId,
        driverId: driverId,
        location: position,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alerte SOS envoyée — administration notifiée'),
          backgroundColor: AppTheme.errorRed,
          duration: Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur SOS: $e'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Future<void> _onArrivedAtPickup() async {
    if (_booking == null || _isUpdating) return;
    HapticFeedbackHelper.medium();
    setState(() => _isUpdating = true);
    try {
      await _firestore.updateRideStatus(
        bookingId: widget.bookingId,
        rideStatus: 'arrived',
      );
      await _publishArrivalInRideChat();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _onStartRide() async {
    if (_booking == null || _isUpdating) return;
    HapticFeedbackHelper.medium();
    setState(() => _isUpdating = true);
    try {
      await _firestore.updateRideStatus(
        bookingId: widget.bookingId,
        rideStatus: 'en_route',
      );
      _updateRoute();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _onArrivedAtDestination() async {
    if (_booking == null || _isUpdating) return;
    HapticFeedbackHelper.medium();
    setState(() => _isUpdating = true);
    try {
      await _firestore.updateRideStatus(
        bookingId: widget.bookingId,
        rideStatus: 'arrived_destination',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _cancelCurrentRide() async {
    if (_booking == null || _isCancelling) return;
    final bookingId = widget.bookingId;
    final result = await showCancelBookingDialog(
      context,
      warningMessage:
          'En cas d\'annulation, la commission vous sera remboursée. '
          'Après 5 annulations de courses acceptées, votre compte sera suspendu.',
    );
    if (result.confirmed != true) return;
    if (!mounted) return;
    setState(() => _isCancelling = true);
    try {
      await _firestore.cancelBooking(
        bookingId,
        cancelReason: result.reason,
        cancelReasonCustom: result.reasonCustom,
        cancelledBy: 'driver',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Course annulée. La commission a été remboursée sur votre portefeuille.',
          ),
          backgroundColor: AppTheme.accentGold,
        ),
      );
      if (mounted) context.go('/driver-dashboard?tab=0');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erreur : ${e.toString().replaceAll('Exception: ', '')}',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  Future<void> _onCompleteRide() async {
    if (_booking == null || _isUpdating) return;
    if (_booking!.status == 'completed' || _booking!.status == 'completing') {
      return;
    }
    HapticFeedbackHelper.medium();
    setState(() => _isUpdating = true);
    await Future<void>.value();

    if (!mounted) return;
    double? routeDistanceKm;
    if (_routePoints != null && _routePoints!.length >= 2) {
      double totalMeters = 0;
      for (int i = 0; i < _routePoints!.length - 1; i++) {
        totalMeters += RouteService.calculateDistance(
          _routePoints![i].latitude,
          _routePoints![i].longitude,
          _routePoints![i + 1].latitude,
          _routePoints![i + 1].longitude,
        );
      }
      if (totalMeters > 0) routeDistanceKm = totalMeters / 1000;
    }
    final distKm = BookingEstimateHelper.distanceKmForCompletion(
      _booking!,
      routeDistanceKm: routeDistanceKm,
    );
    final durMin = BookingEstimateHelper.durationMinutesForCompletion(
      _booking!,
    );

    RideCompletionResult result;
    try {
      result = await RideCompletionService.completeRide(
        bookingId: widget.bookingId,
        actualDistanceKm: distKm,
        actualDurationMinutes: durMin,
        completedBy: 'driver',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible de finaliser la course. Vérifiez votre connexion et réessayez.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isUpdating = false);

    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Course terminée'),
          backgroundColor: AppTheme.accentGold,
        ),
      );
      context.go('/driver-dashboard?tab=0');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error ?? 'Erreur'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  bool _isAtPickupPhase(String status) =>
      status == 'arrived' || status == 'driver_arrived';

  @override
  Widget build(BuildContext context) {
    if (_booking == null) {
      final sp = ResponsiveHelper.spacing(context);
      final bodySize = ResponsiveHelper.bodyFontSize(context);
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: AppTheme.accentGold),
              SizedBox(height: sp * 2),
              Text(
                'Chargement...',
                style: GoogleFonts.poppins(
                  fontSize: bodySize,
                  color: AppTheme.grey600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_booking!.status == 'completed' || _booking!.status == 'cancelled') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isDisposed) context.go('/driver-dashboard?tab=0');
      });
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.accentGold),
        ),
      );
    }

    final status = _booking!.rideStatus ?? 'driver_approaching';
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    final nextTarget = _getNextNavigationTarget();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final appBarIconColor = isDark
        ? AppTheme.darkAccentYellow
        : AppTheme.primaryBlack;
    final appBarTitleColor = isDark ? Colors.white : AppTheme.primaryBlack;

    if (status == 'driver_approaching' &&
        nextTarget != null &&
        !_navOfferShown) {
      _navOfferShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _isDisposed) return;
        _showNavOfferDialog(nextTarget);
      });
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Terminez ou annulez la course pour quitter cet écran.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor:
              theme.appBarTheme.backgroundColor ??
              theme.scaffoldBackgroundColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: Icon(Icons.emergency_rounded, color: AppTheme.errorRed),
              tooltip: 'SOS',
              onPressed: _onSOS,
            ),
            IconButton(
              icon: _isCancelling
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: appBarIconColor,
                      ),
                    )
                  : Icon(Icons.cancel_outlined, color: appBarIconColor),
              tooltip: 'Annuler la course',
              onPressed: _isCancelling ? null : () => _cancelCurrentRide(),
            ),
          ],
          title: Text(
            RidePhaseStatusBanner.phaseLabel(
              _booking?.rideStatus,
              forDriver: true,
            ),
            style: GoogleFonts.poppins(
              fontSize: ResponsiveHelper.subtitleFontSize(context) + 2,
              fontWeight: FontWeight.w600,
              color: appBarTitleColor,
            ),
          ),
        ),
        body: Column(
          children: [
            const ConnectivityBanner(),
            if (!_topBannersCollapsed) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _DriverMiniPillButton(
                      icon: Icons.keyboard_arrow_up_rounded,
                      label: 'Masquer',
                      onTap: () => setState(() => _topBannersCollapsed = true),
                    ),
                  ],
                ),
              ),
              if (_booking?.clientName != null || _booking?.clientPhone != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: RideContactCard(
                    name: _clientDetails != null
                        ? _clientDetails!.fullName
                        : (_booking?.clientName?.trim().isNotEmpty == true
                              ? _booking!.clientName!
                              : 'Client'),
                    subtitle: _booking?.clientPhone?.trim().isNotEmpty == true
                        ? 'Client DREBA'
                        : null,
                    avatarUrl: _clientDetails?.profilePhotoUrl,
                  ),
                ),
              if ((_booking?.clientId ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: ClientReliabilityBadge(
                    clientId: _booking?.clientId,
                    clientName: _booking?.clientName,
                    compact: true,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                child: RideTimelineStepper(
                  variant: RideTimelineVariant.driver,
                  bookingStatus: _booking?.status ?? 'accepted',
                  rideStatus: status,
                  compact: true,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                child: RidePhaseStatusBanner(
                  rideStatus: status,
                  forDriver: true,
                  compact: true,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: RideChatButton(
                    onTap: _openRideChat,
                    unreadCount: _chatUnreadCount,
                    compact: false,
                    label: 'Message au client',
                  ),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _DriverMiniPillButton(
                      icon: Icons.keyboard_arrow_down_rounded,
                      label: 'Afficher',
                      onTap: () => setState(() => _topBannersCollapsed = false),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: RepaintBoundary(
                child: ValueListenableBuilder<Position?>(
                  valueListenable: _driverPositionNotifier,
                  builder: (context, driverPos, _) {
                    final driverMarker = driverPos != null
                        ? Marker(
                            markerId: const MarkerId('driver'),
                            position: LatLng(
                              driverPos.latitude,
                              driverPos.longitude,
                            ),
                            icon:
                                DriverIconHelper.getCachedMapIcon(
                                  _booking?.serviceType ??
                                      _booking?.taxiCategory ??
                                      '',
                                ) ??
                                BitmapDescriptor.defaultMarkerWithHue(
                                  BitmapDescriptor.hueOrange,
                                ),
                            flat: true,
                            anchor: const Offset(0.5, 0.5),
                            zIndexInt: 5,
                          )
                        : null;
                    return ModernMapWidget(
                      pickupLocation: pickup,
                      destinationLocation: dest,
                      initialLat: pickup?.latitude ?? 13.5127,
                      initialLng: pickup?.longitude ?? 2.1124,
                      showMyLocationButton: true,
                      showZoomControls: true,
                      routePointsForAnimation:
                          (_routePoints != null && _routePoints!.length >= 3)
                          ? _routePoints
                          : null,
                      customMarkers: driverMarker != null
                          ? [driverMarker]
                          : null,
                    );
                  },
                ),
              ),
            ),
            ValueListenableBuilder<Position?>(
              valueListenable: _driverPositionNotifier,
              builder: (context, driverPos, _) {
                if (_actionPanelCollapsed) {
                  return _buildCollapsedActionPanelHandle();
                }
                return _buildActionPanel(status, nextTarget, driverPos);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionPanel(
    String status,
    LatLng? nextTarget,
    Position? driverPos,
  ) {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final btnHeight = ResponsiveHelper.primaryButtonHeight(context);
    final sectionInset = hp * 0.15;

    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    double? distanceToPickup;
    double? distanceToDest;
    if (driverPos != null) {
      if (pickup != null) {
        distanceToPickup = RouteService.calculateDistance(
          driverPos.latitude,
          driverPos.longitude,
          pickup.latitude,
          pickup.longitude,
        );
      }
      if (dest != null) {
        distanceToDest = RouteService.calculateDistance(
          driverPos.latitude,
          driverPos.longitude,
          dest.latitude,
          dest.longitude,
        );
      }
    }

    final nearPickup =
        distanceToPickup != null && distanceToPickup <= _kNearPickupMeters;
    final nearDestination =
        distanceToDest != null && distanceToDest <= _kNearDestinationMeters;
    final showArrivedAtDest =
        (status == 'en_route' || status == 'departed') && nearDestination;
    final bookingStatus = _booking?.status ?? '';
    final showTerminer =
        status == 'arrived_destination' &&
        bookingStatus != 'completed' &&
        bookingStatus != 'completing';

    final surfaceColor = Theme.of(context).colorScheme.surface;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.46,
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          hp,
          vp,
          hp,
          MediaQuery.of(context).padding.bottom + vp,
        ),
        decoration: BoxDecoration(
          color: surfaceColor,
          boxShadow: ResponsiveHelper.cardShadows(context),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Actions course',
                      style: GoogleFonts.poppins(
                        fontSize: bodySize + 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _DriverMiniPillButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    label: 'Masquer',
                    onTap: () => setState(() => _actionPanelCollapsed = true),
                  ),
                ],
              ),
              SizedBox(height: sp * 1.2),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sectionInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_booking?.pickupAddress != null)
                      _buildAddressRow(
                        Icons.trip_origin,
                        _booking!.pickupAddress,
                        iconSize,
                        bodySize,
                      ),
                    if (_booking?.destinationAddress != null) ...[
                      SizedBox(height: sp),
                      _buildAddressRow(
                        Icons.location_on,
                        _booking!.destinationAddress!,
                        iconSize,
                        bodySize,
                      ),
                    ],
                    if ((status == 'driver_approaching' || status.isEmpty) &&
                        (distanceToPickup != null ||
                            _lastRouteDurationSeconds != null)) ...[
                      SizedBox(height: sp),
                      _buildDistanceEtaRow(
                        distanceMeters:
                            distanceToPickup ?? _lastRouteDistanceMeters,
                        durationSeconds: _lastRouteDurationSeconds,
                        label: 'jusqu\'au point de prise en charge',
                        bodySize: bodySize,
                      ),
                    ],
                    if ((status == 'en_route' || status == 'departed') &&
                        (distanceToDest != null ||
                            _lastRouteDurationSeconds != null)) ...[
                      SizedBox(height: sp),
                      _buildDistanceEtaRow(
                        distanceMeters:
                            distanceToDest ?? _lastRouteDistanceMeters,
                        durationSeconds: _lastRouteDurationSeconds,
                        label: 'jusqu\'à la destination',
                        bodySize: bodySize,
                      ),
                    ],
                    SizedBox(height: sp * 2),
                    Row(
                      children: [
                        if ((status == 'driver_approaching' ||
                                status.isEmpty) &&
                            nextTarget != null)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isUpdating
                                  ? null
                                  : () => _openNavigation(nextTarget),
                              onLongPress:
                                  _isUpdating ||
                                      !DrebaNavigationService
                                          .allowsExternalNavigationFallback
                                  ? null
                                  : () => _openExternalNavigation(nextTarget),
                              icon: Icon(Icons.navigation, size: iconSize + 2),
                              label: const Text('Navigation'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accentGold,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  vertical: btnHeight * 0.5,
                                ),
                              ),
                            ),
                          ),
                        if ((status == 'driver_approaching' ||
                                status.isEmpty) &&
                            nextTarget != null)
                          SizedBox(width: sp),
                        if (status == 'driver_approaching' || status.isEmpty)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isUpdating
                                  ? null
                                  : (nearPickup ? _onArrivedAtPickup : null),
                              icon: _isUpdating
                                  ? SizedBox(
                                      width: iconSize,
                                      height: iconSize,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      Icons.check_circle,
                                      size: iconSize + 2,
                                    ),
                              label: Text(
                                _isUpdating
                                    ? '...'
                                    : (nearPickup
                                          ? 'Je suis arrivé'
                                          : 'Approchez du point de prise en charge'),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: nearPickup
                                    ? AppTheme.primaryGreen
                                    : AppTheme.grey400,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  vertical: btnHeight * 0.5,
                                ),
                              ),
                            ),
                          ),
                        if (_isAtPickupPhase(status))
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isUpdating ? null : _onStartRide,
                              icon: _isUpdating
                                  ? SizedBox(
                                      width: iconSize,
                                      height: iconSize,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(Icons.play_arrow, size: iconSize + 2),
                              label: Text(
                                _isUpdating ? '...' : 'Démarrer la course',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accentGold,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  vertical: btnHeight * 0.5,
                                ),
                              ),
                            ),
                          ),
                        if (status == 'en_route' || status == 'departed') ...[
                          if (nextTarget != null)
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isUpdating
                                    ? null
                                    : () => _openNavigation(nextTarget),
                                onLongPress:
                                    _isUpdating ||
                                        !DrebaNavigationService
                                            .allowsExternalNavigationFallback
                                    ? null
                                    : () => _openExternalNavigation(nextTarget),
                                icon: Icon(
                                  Icons.navigation,
                                  size: iconSize + 2,
                                ),
                                label: const Text('Navigation destination'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.accentGold,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(
                                    vertical: btnHeight * 0.5,
                                  ),
                                ),
                              ),
                            ),
                          if (nextTarget != null) SizedBox(width: sp),
                          if (showArrivedAtDest)
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isUpdating
                                    ? null
                                    : _onArrivedAtDestination,
                                icon: _isUpdating
                                    ? SizedBox(
                                        width: iconSize,
                                        height: iconSize,
                                        child: const CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(Icons.flag, size: iconSize + 2),
                                label: Text(
                                  _isUpdating ? '...' : 'Arrivé à destination',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryGreen,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(
                                    vertical: btnHeight * 0.5,
                                  ),
                                ),
                              ),
                            ),
                          if (showArrivedAtDest) SizedBox(width: sp),
                        ],
                        if (showTerminer)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isUpdating ? null : _onCompleteRide,
                              icon: _isUpdating
                                  ? SizedBox(
                                      width: iconSize,
                                      height: iconSize,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      Icons.check_circle_outline,
                                      size: iconSize + 2,
                                    ),
                              label: Text(
                                _isUpdating
                                    ? 'Finalisation...'
                                    : 'Terminer la course',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accentGold,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                  vertical: btnHeight * 0.5,
                                ),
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
      ),
    );
  }

  Widget _buildCollapsedActionPanelHandle() {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    final surfaceColor = Theme.of(context).colorScheme.surface;
    return Container(
      padding: EdgeInsets.fromLTRB(
        hp,
        vp * 0.7,
        hp,
        MediaQuery.of(context).padding.bottom + vp * 0.7,
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        boxShadow: ResponsiveHelper.cardShadows(context),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _DriverMiniPillButton(
            icon: Icons.keyboard_arrow_up_rounded,
            label: 'Afficher actions',
            onTap: () => setState(() => _actionPanelCollapsed = false),
          ),
        ],
      ),
    );
  }

  Widget _buildDistanceEtaRow({
    required double? distanceMeters,
    required double? durationSeconds,
    required String label,
    required double bodySize,
  }) {
    if (distanceMeters == null || distanceMeters < 0) {
      return const SizedBox.shrink();
    }
    final km = distanceMeters / 1000;
    int? etaMin;
    if (durationSeconds != null && durationSeconds > 0) {
      etaMin = (durationSeconds / 60).ceil().clamp(1, 999);
    } else {
      etaMin = (km / 0.5).round().clamp(1, 999);
    }
    final sp = ResponsiveHelper.spacing(context);
    return Row(
      children: [
        Icon(Icons.schedule, size: bodySize + 2, color: AppTheme.accentGold),
        SizedBox(width: sp),
        Text(
          '${km.toStringAsFixed(1)} km • ~$etaMin min $label',
          style: GoogleFonts.poppins(
            fontSize: bodySize,
            color: AppTheme.grey600,
          ),
        ),
      ],
    );
  }

  Widget _buildAddressRow(
    IconData icon,
    String address, [
    double? iconSz,
    double? bodySz,
  ]) {
    final sz = iconSz ?? ResponsiveHelper.iconSize(context);
    final fs = bodySz ?? ResponsiveHelper.bodyFontSize(context);
    final sp = ResponsiveHelper.spacing(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: sz, color: AppTheme.accentGold),
        SizedBox(width: sp),
        Expanded(
          child: Text(
            address,
            style: GoogleFonts.poppins(
              fontSize: fs,
              color: AppTheme.primaryBlack,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _DriverMiniPillButton extends StatelessWidget {
  const _DriverMiniPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(14);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.primaryOrange.withOpacity(isDark ? 0.16 : 0.11),
            borderRadius: radius,
            border: Border.all(
              color: AppTheme.primaryOrange.withOpacity(isDark ? 0.42 : 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppTheme.primaryOrange),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
