import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/driver_model.dart';
import '../../../../core/services/driver_scoring_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/services/security_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/utils/driver_marker_animator.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_eta_tracker.dart';
import '../../../../core/utils/locked_price_helper.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../../core/utils/route_progress_helper.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/widgets/ride_chat_sheet.dart';
import '../../../../core/widgets/ride_chat_fab.dart';
import '../../../../core/widgets/ride_chat_in_app_listener.dart';
import '../../../../core/widgets/ride_in_app_toast.dart';
import '../../../../core/widgets/skeleton_loading.dart';
import '../../../../core/widgets/client_booking_fare_display.dart';
import '../../../../core/widgets/dreba_confirm_dialog.dart';
import '../../../reservation/presentation/widgets/cancel_booking_dialog.dart';
import '../widgets/active_ride/active_ride_widgets.dart';

/// Nouvelle page d'attente chauffeur (pré-pickup) :
/// - suivi live de la position chauffeur vers le pickup
/// - statut d'arrivée chauffeur en direct
/// - bascule automatique vers la page legacy quand la course démarre.
class ClientDriverWaitingPage extends StatefulWidget {
  const ClientDriverWaitingPage({
    super.key,
    required this.bookingId,
    this.embeddedInUnifiedRide = false,
  });

  final String bookingId;

  /// Intégré dans [ActiveRidePage] : pas de redirection vers /active-ride.
  final bool embeddedInUnifiedRide;

  @override
  State<ClientDriverWaitingPage> createState() =>
      _ClientDriverWaitingPageState();
}

class _ClientDriverWaitingPageState extends State<ClientDriverWaitingPage> {
  static const bool _useDriverWaitingRefonte = true;
  static const Duration _routeRefreshThrottle = Duration(seconds: 12);
  static const Duration _postAcceptanceGrace = Duration(minutes: 5);

  final FirestoreService _firestore = FirestoreService();
  final SecurityService _securityService = SecurityService();
  StreamSubscription<Booking?>? _bookingSubscription;

  Booking? _booking;
  Driver? _driverDetails;
  String? _driverDetailsId;
  double? _driverRating;
  bool _isLoadingDriverDetails = false;
  bool _isCancelling = false;
  bool _isNotifyingComingOut = false;
  bool _isDisposed = false;
  bool _redirectedToLegacy = false;
  bool _hasSeenBooking = false;
  bool _isBottomPanelCollapsed = false;
  int _chatUnreadCount = 0;
  bool _chatSheetOpen = false;
  RideChatInAppListener? _chatListener;
  String? _lastDriverLocationKey;
  bool _routeRefreshInFlight = false;

  DateTime? _lastRouteRefresh;
  DateTime? _lastMotionUiAt;
  List<LatLng>? _routePoints;
  double? _etaDistanceKm;
  int? _etaMinutes;
  Position? _clientPosition;

  final LocalEtaTracker _etaTracker = LocalEtaTracker();
  final DriverMarkerAnimator _driverMarkerAnimator = DriverMarkerAnimator();
  Timer? _etaTickTimer;
  int? _displayEtaMinutes;
  double? _displayEtaDistanceKm;
  Duration? _acceptanceGraceRemaining;

  @override
  void initState() {
    super.initState();
    DriverIconHelper.preloadMapIcons();
    MapUberStyleHelper.preload();
    _driverMarkerAnimator.bindOnTick(() {
      if (_isDisposed || !mounted) return;
      final now = DateTime.now();
      if (_lastMotionUiAt != null &&
          now.difference(_lastMotionUiAt!) <
              const Duration(milliseconds: 150)) {
        return;
      }
      _lastMotionUiAt = now;
      // Rebuild ciblé via tick (carte + ETA display déjà gérés à 1s).
      setState(() {});
    });
    _etaTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tickLocalEta();
      _refreshAcceptanceGraceCountdown();
    });
    _loadClientPosition();
    _bookingSubscription = _firestore
        .watchBooking(widget.bookingId)
        .listen(_onBookingUpdate);
    _chatListener = RideChatInAppListener(
      firestore: _firestore,
      bookingId: widget.bookingId,
      ownRole: 'client',
      isChatOpen: () => _chatSheetOpen,
      onUnreadChanged: (delta) {
        if (!mounted) return;
        setState(() => _chatUnreadCount += delta);
        if (delta > 0 && !_chatSheetOpen) {
          RideInAppToast.showChatMessage(
            context,
            message: delta == 1
                ? 'Nouveau message du chauffeur'
                : '$delta nouveaux messages du chauffeur',
            onOpen: _openRideChat,
          );
        }
      },
    )..start();
    if (!widget.embeddedInUnifiedRide) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed && mounted) {
          context.go('/active-ride/${widget.bookingId}');
        }
      });
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _etaTickTimer?.cancel();
    _driverMarkerAnimator.dispose();
    _bookingSubscription?.cancel();
    _bookingSubscription = null;
    _chatListener?.dispose();
    _chatListener = null;
    super.dispose();
  }

  void _onBookingUpdate(Booking? booking) {
    if (_isDisposed || !mounted) return;
    if (booking == null) {
      setState(() => _booking = null);
      if (_hasSeenBooking) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_isDisposed && mounted) _goBackToDashboard();
        });
      }
      return;
    }
    _hasSeenBooking = true;

    final locationChanged = _markDriverLocationIfChanged(booking);
    final statusChanged =
        _booking?.rideStatus != booking.rideStatus ||
        _booking?.status != booking.status;

    if (locationChanged || statusChanged || _booking == null) {
      setState(() => _booking = booking);
    } else {
      _booking = booking;
    }

    if (locationChanged) {
      final driverPos = _getDriverLatLng();
      if (driverPos != null) {
        final heading = _readDriverHeading(booking);
        final speed = _readDriverSpeedKmh(booking);
        _driverMarkerAnimator.onGpsUpdate(
          driverPos,
          heading: heading,
          speedKmh: speed,
        );
      }
    }

    _handleRedirects(booking);
    _ensureDriverDetailsLoaded(booking.driverId);
    _refreshAcceptanceGraceCountdown(silent: true);
    // Respecte le throttle 12 s (évite flicker ETA) ; le marqueur bouge via MotionEngine.
    if (locationChanged || statusChanged) {
      _refreshRouteAndEtaIfNeeded(force: statusChanged);
    }
  }

  bool _markDriverLocationIfChanged(Booking booking) {
    final loc = booking.driverLocation;
    if (loc == null) return false;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return false;
    final key = '${lat}_${lng}';
    if (key == _lastDriverLocationKey) return false;
    _lastDriverLocationKey = key;
    return true;
  }

  void _blockRideExit() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Terminez ou annulez la course pour quitter cet écran.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _wrapRideExitGuard(Widget child) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _blockRideExit();
      },
      child: child,
    );
  }

  void _goBackToDashboard() {
    if (!mounted) return;
    final reset = DateTime.now().millisecondsSinceEpoch;
    context.go('/client-dashboard?tab=0&reset=$reset');
  }

  void _handleRedirects(Booking booking) {
    final status = booking.status;
    final rideStatus = booking.rideStatus ?? 'driver_approaching';

    if (status == 'completed' || status == 'cancelled') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed && mounted) {
          _goBackToDashboard();
        }
      });
      return;
    }

    if (rideStatus == 'en_route' ||
        rideStatus == 'departed' ||
        rideStatus == 'arrived_destination') {
      if (widget.embeddedInUnifiedRide) return;
      if (_redirectedToLegacy) return;
      _redirectedToLegacy = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed && mounted) {
          context.go('/active-ride/${widget.bookingId}');
        }
      });
    }
  }

  Future<void> _loadClientPosition() async {
    try {
      final pos = await LocationService.getCurrentPosition();
      if (!_isDisposed && mounted) {
        setState(() => _clientPosition = pos);
      }
    } catch (_) {}
  }

  void _ensureDriverDetailsLoaded(String? driverId) {
    if (driverId == null || driverId.isEmpty) return;
    if (_isLoadingDriverDetails || _driverDetailsId == driverId) return;
    _loadDriverDetails(driverId);
  }

  Future<void> _loadDriverDetails(String driverId) async {
    if (_isLoadingDriverDetails || _driverDetailsId == driverId) return;
    if (mounted) setState(() => _isLoadingDriverDetails = true);
    try {
      final driver = await _firestore.getDriver(driverId);
      if (_isDisposed || !mounted) return;
      setState(() {
        _driverDetails = driver;
        _driverDetailsId = driverId;
      });

      final stats = await DriverScoringService().getDriverStats(driverId);
      final rating = (stats['rating'] as num?)?.toDouble();
      if (!_isDisposed && mounted && rating != null && rating > 0) {
        setState(() => _driverRating = rating);
      }
    } finally {
      if (!_isDisposed && mounted) {
        setState(() => _isLoadingDriverDetails = false);
      }
    }
  }

  Future<void> _refreshRouteAndEtaIfNeeded({bool force = false}) async {
    final booking = _booking;
    if (booking == null || _routeRefreshInFlight) return;
    if (!force &&
        _lastRouteRefresh != null &&
        DateTime.now().difference(_lastRouteRefresh!) < _routeRefreshThrottle) {
      return;
    }
    final driver = _getDriverLatLng();
    final pickup = _getPickupLatLng();
    if (driver == null || pickup == null) return;

    _routeRefreshInFlight = true;
    _lastRouteRefresh = DateTime.now();
    try {
      final route = await RouteService.calculateRoute(
        startLat: driver.latitude,
        startLng: driver.longitude,
        endLat: pickup.latitude,
        endLng: pickup.longitude,
      );

      if (_isDisposed || !mounted) return;
      final distanceM = (route?['distance'] as num?)?.toDouble();
      final durationS = (route?['duration'] as num?)?.toDouble();

      setState(() {
        _routePoints = RouteService.latLngPolyline(route);
        _etaDistanceKm = distanceM != null ? distanceM / 1000 : null;
        _etaMinutes = durationS != null
            ? (durationS / 60).ceil().clamp(1, 999)
            : null;
        if (durationS != null && _etaDistanceKm != null) {
          _etaTracker.applyApiReading(
            etaSeconds: durationS.round().clamp(1, 999 * 60),
            distanceKm: _etaDistanceKm!,
          );
          _displayEtaMinutes = _etaMinutes;
          _displayEtaDistanceKm = _etaDistanceKm;
        }
      });
    } catch (_) {
      // Fallback instantané sans bloquer l'UI (distance à vol d'oiseau)
      if (!_isDisposed && mounted) {
        final distanceM = RouteService.calculateDistance(
          driver.latitude,
          driver.longitude,
          pickup.latitude,
          pickup.longitude,
        );
        final fallbackSeconds =
            ((distanceM / 1000) / 0.45 * 60).round().clamp(1, 999 * 60);
        setState(() {
          _etaDistanceKm = distanceM / 1000;
          _etaMinutes = (fallbackSeconds / 60).ceil().clamp(1, 999);
          _etaTracker.applyApiReading(
            etaSeconds: fallbackSeconds,
            distanceKm: _etaDistanceKm!,
          );
          _displayEtaMinutes = _etaMinutes;
          _displayEtaDistanceKm = _etaDistanceKm;
        });
      }
    } finally {
      _routeRefreshInFlight = false;
    }
  }

  LatLng? _getPickupLatLng() {
    final location = _booking?.pickupLocation;
    if (location == null) return null;
    final lat = location['lat'] ?? location['latitude'];
    final lng = location['lng'] ?? location['longitude'] ?? location['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  LatLng? _getDriverLatLng() {
    final location = _booking?.driverLocation;
    if (location == null) return null;
    final lat = location['lat'] ?? location['latitude'];
    final lng = location['lng'] ?? location['longitude'] ?? location['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  double? _readDriverHeading(Booking booking) {
    final heading = booking.driverLocation?['heading'];
    if (heading is num && heading >= 0) return heading.toDouble();
    return null;
  }

  double? _readDriverSpeedKmh(Booking booking) {
    final speed = booking.driverLocation?['speedKmh'];
    if (speed is num && speed >= 0) return speed.toDouble();
    return null;
  }

  void _refreshAcceptanceGraceCountdown({bool silent = false}) {
    if (_isDisposed || !mounted) return;
    final acceptedAt = _booking?.commissionDeductedAt;
    Duration? next;
    if (acceptedAt != null) {
      final graceEnd = acceptedAt.add(_postAcceptanceGrace);
      final remaining = graceEnd.difference(DateTime.now());
      next = remaining.isNegative ? Duration.zero : remaining;
    }
    if (next == _acceptanceGraceRemaining) return;
    if (silent) {
      _acceptanceGraceRemaining = next;
      return;
    }
    setState(() => _acceptanceGraceRemaining = next);
  }

  String _formatGraceCountdown(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _buildAcceptanceGraceBanner() {
    final remaining = _acceptanceGraceRemaining;
    if (remaining == null) return const SizedBox.shrink();
    final inGrace = remaining > Duration.zero;
    final accent =
        inGrace ? ActiveRideTokens.drebaYellow : ActiveRideTokens.dangerRed;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: inGrace ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(ActiveRideTokens.softRadius),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            inGrace
                ? 'Compte à rebours : ${_formatGraceCountdown(remaining)}'
                : 'Délai de 5 min écoulé',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: ActiveRideTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            inGrace
                ? 'Après ce délai, des frais d\'annulation s\'appliquent. Seules les annulations après acceptation chauffeur comptent vers la limite de 5.'
                : 'Frais d\'annulation possibles (100–300 FCFA). 5 annulations après acceptation = suspension du compte.',
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: ActiveRideTokens.textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  String _paymentMethodLabel(String? method) {
    switch ((method ?? '').toLowerCase()) {
      case 'wallet':
        return 'Payé par wallet';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'cash':
        return 'Espèces';
      default:
        return method == null || method.isEmpty ? 'Paiement' : method;
    }
  }

  IconData _paymentMethodIcon(String? method) {
    switch ((method ?? '').toLowerCase()) {
      case 'wallet':
        return Icons.account_balance_wallet_rounded;
      case 'nita':
      case 'amana':
        return Icons.qr_code_rounded;
      case 'cash':
        return Icons.payments_rounded;
      default:
        return Icons.account_balance_wallet_rounded;
    }
  }

  String _vehicleLabelForSheet() {
    final brand = _driverDetails?.vehicleBrand?.trim();
    final color = _driverDetails?.vehicleColor?.trim();
    final parts = <String>[];
    if (brand != null && brand.isNotEmpty) parts.add(brand);
    if (color != null && color.isNotEmpty) parts.add(color);
    return parts.isEmpty ? _vehicleLabel() : parts.join(' • ');
  }

  void _openPreTripAssistanceSheet() {
    HapticFeedbackHelper.light();
    showActiveRideAssistanceSheet(
      context: context,
      onShare: _shareCurrentRide,
      onPolice: _callPoliceDirectly,
      onLostItem: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Signalement d\'objet perdu disponible une fois la course terminée.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      onOpenMaps: _openPickupInMaps,
    );
  }

  Future<void> _callPoliceDirectly() async {
    final policeTel = Uri.parse('tel:17');
    if (await canLaunchUrl(policeTel)) {
      await launchUrl(policeTel);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Impossible d\'ouvrir l\'appel vers la police'),
        backgroundColor: AppTheme.errorRed,
      ),
    );
  }

  Future<void> _openPickupInMaps() async {
    final pickup = _getPickupLatLng();
    if (pickup == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Point de prise en charge indisponible'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${pickup.latitude},${pickup.longitude}',
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _tickLocalEta() {
    if (_isDisposed || !mounted) return;
    final pickup = _getPickupLatLng();
    if (pickup == null || !_etaTracker.hasBaseline) return;

    final driver = _driverMarkerAnimator.displayPosition ?? _getDriverLatLng();
    final tick = _etaTracker.tick(driver: driver, destination: pickup);
    final nextMinutes = tick.minutes;
    final nextDistance = tick.distanceKm;
    if (nextMinutes == _displayEtaMinutes &&
        nextDistance != null &&
        _displayEtaDistanceKm != null &&
        (nextDistance - _displayEtaDistanceKm!).abs() < 0.01) {
      return;
    }
    setState(() {
      _displayEtaMinutes = nextMinutes ?? _displayEtaMinutes;
      _displayEtaDistanceKm = nextDistance ?? _displayEtaDistanceKm;
    });
  }

  int? get _effectiveEtaMinutes => _displayEtaMinutes ?? _etaMinutes;

  double? get _effectiveEtaDistanceKm =>
      _displayEtaDistanceKm ?? _etaDistanceKm;

  String _driverName() {
    final driverName = _driverDetails?.fullName.trim();
    if (driverName != null && driverName.isNotEmpty) return driverName;
    final fallback = _booking?.driverName?.trim();
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return 'Votre chauffeur';
  }

  String _vehicleLabel() {
    final vehicleBrand = _driverDetails?.vehicleBrand?.trim();
    final vehicleColor = _driverDetails?.vehicleColor?.trim();
    final plate = _driverDetails?.plate?.trim();
    final service = _driverDetails?.serviceType?.trim();
    final parts = <String>[];
    if (service != null && service.isNotEmpty) parts.add(service);
    if (vehicleBrand != null && vehicleBrand.isNotEmpty) {
      parts.add(vehicleBrand);
    }
    if (vehicleColor != null && vehicleColor.isNotEmpty) {
      parts.add(vehicleColor);
    }
    if (plate != null && plate.isNotEmpty) parts.add(plate.toUpperCase());
    if (parts.isNotEmpty) return parts.join(' • ');
    return 'Véhicule en approche';
  }

  Widget _buildDriverOrVehiclePhoto({
    required double size,
    required double iconSize,
    BorderRadius? borderRadius,
  }) {
    final profileUrl = (_driverDetails?.profilePhotoUrl ?? '').trim();
    final vehicleUrl = (_driverDetails?.vehiclePhotoUrl ?? '').trim();
    final imageUrl = profileUrl.isNotEmpty
        ? profileUrl
        : (vehicleUrl.isNotEmpty ? vehicleUrl : '');
    final fallbackIcon = Icon(Icons.person_rounded, size: iconSize);
    final image = imageUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => fallbackIcon,
          )
        : fallbackIcon;
    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: SizedBox(width: size, height: size, child: image),
      );
    }
    return SizedBox(width: size, height: size, child: image);
  }

  String _statusLabel() {
    final rideStatus = _booking?.rideStatus ?? 'driver_approaching';
    if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
      return 'Votre chauffeur vous attend';
    }
    if (_effectiveEtaMinutes != null) {
      return 'Votre chauffeur arrive dans $_effectiveEtaMinutes min';
    }
    return 'Votre chauffeur arrive';
  }

  String _distanceLabel() {
    if (_effectiveEtaDistanceKm != null) {
      final etaKm = _effectiveEtaDistanceKm!;
      if (etaKm < 1) {
        return 'À ${(etaKm * 1000).toStringAsFixed(0)} m du pickup';
      }
      return 'À ${etaKm.toStringAsFixed(1)} km du pickup';
    }
    final driver = _getDriverLatLng();
    final pickup = _getPickupLatLng();
    if (driver == null || pickup == null) {
      return 'Position en cours de mise à jour';
    }
    final distanceMeters = RouteService.calculateDistance(
      driver.latitude,
      driver.longitude,
      pickup.latitude,
      pickup.longitude,
    );
    if (distanceMeters < 1000) {
      return 'À ${distanceMeters.toStringAsFixed(0)} m du pickup';
    }
    return 'À ${(distanceMeters / 1000).toStringAsFixed(1)} km du pickup';
  }

  Future<void> _cancelCurrentRide() async {
    final booking = _booking;
    if (booking == null || _isCancelling) return;
    final bookingId = booking.bookingId;
    if (bookingId == null || bookingId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Référence de course introuvable'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final result = await showCancelBookingDialog(
      context,
      warningMessage: _booking?.commissionDeductedAt != null
          ? 'Cette annulation compte dans votre quota de 5 annulations après acceptation chauffeur.'
          : null,
    );
    if (result.confirmed != true || !mounted) return;

    setState(() => _isCancelling = true);
    try {
      final penaltyResult = await _firestore.cancelBooking(
        bookingId,
        cancelReason: result.reason,
        cancelReasonCustom: result.reasonCustom,
        cancelledBy: 'client',
      );
      if (!mounted) return;
      final penaltyText =
          penaltyResult?.userMessage ?? 'Aucune pénalité appliquée.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Course annulée. $penaltyText'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      _goBackToDashboard();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur annulation: ${e.toString()}'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  Future<void> _onSOS() async {
    final booking = _booking;
    if (booking == null) return;
    final ok = await showDrebaConfirmDialog(
      context: context,
      style: DrebaConfirmStyle.waiting,
      icon: Icons.emergency_rounded,
      title: 'SOS — Urgence',
      message:
          'Envoyer une alerte SOS à l\'équipe Dréba avec votre position et les détails de la course ?\n\nEn cas de danger immédiat, appelez aussi le 17.',
      cancelLabel: 'Annuler',
      confirmLabel: 'Envoyer SOS',
      isDestructive: true,
    );
    if (ok != true || !mounted) return;

    try {
      final position = await LocationService.getCurrentPosition();
      if (position == null) {
        throw Exception('Position indisponible');
      }
      var clientId = booking.clientId ?? '';
      if (clientId.isEmpty) {
        clientId = (await SessionService.getClientId())?.trim() ?? '';
      }
      if (clientId.isEmpty) {
        final phone = await SessionService.getClientPhoneE164();
        if (phone != null && phone.isNotEmpty) clientId = phone;
      }
      if (clientId.isEmpty) {
        throw Exception('Client non identifié');
      }

      await _securityService.triggerSOS(
        bookingId: widget.bookingId,
        triggeredBy: 'client',
        actorId: clientId,
        clientId: clientId,
        driverId: booking.driverId,
        location: position,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Alerte SOS envoyée — l\'administration a été notifiée',
          ),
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

  Future<void> _openRideChat() async {
    final booking = _booking;
    if (booking == null) return;
    final clientId = (await SessionService.getClientId())?.trim();
    final clientPhone = (await SessionService.getClientPhoneE164())?.trim();
    final sessionClientName = (await SessionService.getClientName())?.trim();
    final bookingClientName = booking.clientName?.trim();
    final clientName =
        (sessionClientName != null && sessionClientName.isNotEmpty)
        ? sessionClientName
        : ((bookingClientName != null && bookingClientName.isNotEmpty)
              ? bookingClientName
              : 'Client');
    final senderId = (clientId != null && clientId.isNotEmpty)
        ? clientId
        : ((clientPhone != null && clientPhone.isNotEmpty)
              ? clientPhone
              : (booking.clientId ?? booking.clientPhone ?? 'client_unknown'));

    if (!mounted) return;
    setState(() {
      _chatSheetOpen = true;
      _chatUnreadCount = 0;
    });
    ScaffoldMessenger.of(context).clearSnackBars();
    await showRideChatSheet(
      context: context,
      bookingId: widget.bookingId,
      currentUser: RideChatIdentity(
        role: 'client',
        id: senderId,
        name: clientName,
        phone: clientPhone ?? booking.clientPhone,
      ),
      counterpartName: _driverName(),
    );
    if (mounted) setState(() => _chatSheetOpen = false);
  }

  Future<void> _shareCurrentRide() async {
    final booking = _booking;
    if (booking == null) return;
    final pickup = _getPickupLatLng();
    final dest = LatLng(
      (booking.destinationLocation?['latitude'] as num?)?.toDouble() ??
          (booking.destinationLocation?['lat'] as num?)?.toDouble() ??
          0.0,
      (booking.destinationLocation?['longitude'] as num?)?.toDouble() ??
          (booking.destinationLocation?['lng'] as num?)?.toDouble() ??
          0.0,
    );
    final url = (dest.latitude != 0.0 || dest.longitude != 0.0)
        ? 'https://www.google.com/maps/dir/?api=1&destination=${dest.latitude},${dest.longitude}'
        : (pickup != null
              ? 'https://www.google.com/maps?q=${pickup.latitude},${pickup.longitude}'
              : 'https://www.google.com/maps');
    await Share.share(
      '🚕 Dreba - Ma course est en cours.\nSuivi: $url',
      subject: 'Partager mon trajet',
    );
  }

  Future<void> _notifyDriverComingOut() async {
    if (_isNotifyingComingOut) return;
    setState(() => _isNotifyingComingOut = true);
    try {
      final booking = _booking;
      if (booking == null) return;
      final clientId = (await SessionService.getClientId())?.trim();
      final clientPhone = (await SessionService.getClientPhoneE164())?.trim();
      final sessionClientName = (await SessionService.getClientName())?.trim();
      final senderName =
          (sessionClientName != null && sessionClientName.isNotEmpty)
          ? sessionClientName
          : ((booking.clientName?.trim().isNotEmpty ?? false)
                ? booking.clientName!.trim()
                : 'Client');
      final senderId = (clientId != null && clientId.isNotEmpty)
          ? clientId
          : ((clientPhone != null && clientPhone.isNotEmpty)
                ? clientPhone
                : (booking.clientId ??
                      booking.clientPhone ??
                      'client_unknown'));
      await _firestore.sendRideChatMessage(
        bookingId: widget.bookingId,
        senderRole: 'client',
        senderId: senderId,
        senderName: senderName,
        senderPhone: clientPhone ?? booking.clientPhone,
        text: 'Je sors, j’arrive au véhicule.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Message envoyé au chauffeur.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Impossible d’envoyer le message: $e'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isNotifyingComingOut = false);
    }
  }

  Widget _buildMap({bool gesturesEnabled = true}) {
    final pickup = _getPickupLatLng();
    final rawDriver = _getDriverLatLng();
    final driver = _driverMarkerAnimator.displayPosition ?? rawDriver;
    final client = _clientPosition != null
        ? LatLng(_clientPosition!.latitude, _clientPosition!.longitude)
        : null;

    final markers = <Marker>[];
    if (driver != null) {
      final icon =
          DriverIconHelper.getCachedMapIcon(
            _booking?.serviceType ?? _booking?.taxiCategory ?? '',
          ) ??
          BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
      markers.add(
        Marker(
          markerId: const MarkerId('driver'),
          position: driver,
          icon: icon,
          flat: true,
          rotation: _driverMarkerAnimator.displayHeading,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 5,
        ),
      );
    }
    if (client != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('client'),
          position: client,
          icon: MapUberStyleHelper.clientDotIcon,
          anchor: const Offset(0.5, 0.5),
          flat: true,
          zIndexInt: 4,
        ),
      );
    }

    final progressiveRoute = (_routePoints != null &&
            _routePoints!.length >= 2 &&
            driver != null)
        ? RouteProgressHelper.remainingPolyline(_routePoints!, driver)
        : _routePoints;

    return ModernMapWidget(
      pickupLocation: pickup ?? driver,
      destinationLocation: null,
      routePointsForAnimation: progressiveRoute,
      customMarkers: markers.isNotEmpty ? markers : null,
      showMyLocationButton: true,
      animatePulse: true,
      clientLocation: client,
      scrollGesturesEnabled: gesturesEnabled,
      zoomGesturesEnabled: gesturesEnabled,
    );
  }

  Widget _buildDriverWaitingRefonte({required Booking booking}) {
    return _buildPreTripLayout(
      booking: booking,
      mode: PreTripSheetMode.approaching,
    );
  }

  Widget _buildDriverArrivedRefonte({required Booking booking}) {
    return _buildPreTripLayout(
      booking: booking,
      mode: PreTripSheetMode.arrived,
    );
  }

  Widget _buildPreTripLayout({
    required Booking booking,
    required PreTripSheetMode mode,
  }) {
    final sheetReserve = ActiveRideTokens.sheetReserveHeight(
      context: context,
      collapsed: _isBottomPanelCollapsed,
    );
    final progress = _effectiveEtaDistanceKm != null
        ? (1 - (_effectiveEtaDistanceKm!.clamp(0.0, 6.0) / 6)).clamp(0.12, 0.95)
        : 0.55;
    final amount = LockedPriceHelper.contractPrice(booking) ??
        booking.estimatedPrice;
    final plate = _driverDetails?.plate?.trim();
    final avatarUrl = (_driverDetails?.profilePhotoUrl ?? '').trim();
    final etaMin = _effectiveEtaMinutes;
    final arrivalLabel = etaMin != null ? '≈ $etaMin min' : null;

    return _wrapRideExitGuard(
      Scaffold(
        backgroundColor: ActiveRideTokens.scaffoldBg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: _buildMap(
                  gesturesEnabled: _isBottomPanelCollapsed,
                ),
              ),
            ),
            // Barrière transparente : les gestes du sheet ne passent plus à la carte
            // (critique sur « chauffeur arrive » / sheet plus haut).
            if (!_isBottomPanelCollapsed)
              const Positioned.fill(
                child: AbsorbPointer(child: SizedBox.expand()),
              ),
            ...FloatingButtons.positionedChildren(
              context: context,
              onBack: () {
                HapticFeedbackHelper.light();
                _blockRideExit();
              },
              onAssistance: _openPreTripAssistanceSheet,
              onSos: _onSOS,
              bottomInset: sheetReserve,
              showSpeedometer: false,
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 14,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: ActiveRideTokens.softShadow(),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: ActiveRideTokens.safetyGreen,
                              shape: BoxShape.circle,
                            ),
                          )
                          .animate(
                            onPlay: (controller) =>
                                controller.repeat(reverse: true),
                          )
                          .fade(duration: 900.ms),
                      const SizedBox(width: 6),
                      Text(
                        'Dreba Live',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ActiveRideTokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: RepaintBoundary(
                child: AnimatedSwitcher(
                  duration: ActiveRideTokens.animDuration,
                  switchInCurve: ActiveRideTokens.animCurve,
                  switchOutCurve: ActiveRideTokens.animCurve,
                  child: _isBottomPanelCollapsed
                      ? CollapsedPreTripBar(
                          key: ValueKey('collapsed-${mode.name}'),
                          mode: mode,
                          onExpand: () =>
                              setState(() => _isBottomPanelCollapsed = false),
                        )
                      : PreTripStatusSheet(
                          key: ValueKey('sheet-${mode.name}'),
                          mode: mode,
                          driverName: _driverName(),
                          driverAvatarUrl:
                              avatarUrl.isNotEmpty ? avatarUrl : null,
                          driverRating: _driverRating,
                          vehicleLabel: _vehicleLabelForSheet(),
                          plate: plate,
                          unreadCount: _chatUnreadCount,
                          amountFcfa: amount,
                          paymentLabel:
                              _paymentMethodLabel(booking.paymentMethod),
                          paymentIcon:
                              _paymentMethodIcon(booking.paymentMethod),
                          distanceKm: _effectiveEtaDistanceKm ??
                              booking.estimatedDistance,
                          durationMin: etaMin ?? booking.estimatedDuration,
                          progress: progress,
                          pickupTimeLabel: 'Maintenant',
                          arrivalTimeLabel: arrivalLabel,
                          isCancelling: _isCancelling,
                          arrivedAt: booking.arrivedAt,
                          onComingOut: _notifyDriverComingOut,
                          isNotifyingComingOut: _isNotifyingComingOut,
                          graceBanner: mode == PreTripSheetMode.approaching
                              ? _buildAcceptanceGraceBanner()
                              : null,
                          onMasquer: () =>
                              setState(() => _isBottomPanelCollapsed = true),
                          onMessage: _openRideChat,
                          onSafetyTap: _openPreTripAssistanceSheet,
                          onShare: _shareCurrentRide,
                          onCancel: _cancelCurrentRide,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;
    if (booking == null) {
      if (_hasSeenBooking) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_isDisposed && mounted) _goBackToDashboard();
        });
      }
      return const SkeletonPageLoading(
        message: 'Chargement du suivi chauffeur...',
      );
    }

    final rideStatus = booking.rideStatus ?? 'driver_approaching';
    if (rideStatus == 'en_route' ||
        rideStatus == 'departed' ||
        rideStatus == 'arrived_destination') {
      return const SkeletonPageLoading(
        message: 'Redirection vers la course en cours…',
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ratingText = _driverRating != null
        ? _driverRating!.toStringAsFixed(1)
        : '--';

    if (_useDriverWaitingRefonte) {
      if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
        return _buildDriverArrivedRefonte(booking: booking);
      }
      return _buildDriverWaitingRefonte(booking: booking);
    }

    final fareWidget = ClientBookingFareDisplay(
      booking: booking,
      mainFontSize: 16,
    );

    return _wrapRideExitGuard(
      Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: RepaintBoundary(child: _buildMap())),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        (isDark ? AppTheme.darkScaffold : AppTheme.grey50)
                            .withValues(alpha: 0.95),
                      ],
                      stops: const [0.58, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Material(
                      color:
                          (isDark
                                  ? AppTheme.darkSurfaceContainer
                                  : Colors.white)
                              .withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(999),
                      child: IconButton(
                        onPressed: _blockRideExit,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 320,
              child:
                  Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              color: AppTheme.primaryBlack,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _statusLabel(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryBlack,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                      .animate(
                        onPlay: (controller) =>
                            controller.repeat(reverse: true),
                      )
                      .fade(duration: 900.ms),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: _isBottomPanelCollapsed
                  ? SafeArea(
                      top: false,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color:
                              (isDark
                                      ? AppTheme.darkSurfaceContainer
                                      : Colors.white)
                                  .withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 14,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _isBottomPanelCollapsed = false),
                          borderRadius: BorderRadius.circular(24),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  color: AppTheme.primaryOrange,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Infos chauffeur',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(
                            18,
                            10,
                            18,
                            MediaQuery.of(context).padding.bottom + 16,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? AppTheme.darkSurface : Colors.white,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.35 : 0.12,
                                ),
                                blurRadius: 26,
                                offset: const Offset(0, -6),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Center(
                                      child: Container(
                                        width: 42,
                                        height: 4,
                                        margin: const EdgeInsets.only(
                                          bottom: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? AppTheme.grey700
                                              : AppTheme.grey300,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Container(
                                      width: 62,
                                      height: 62,
                                      color: AppTheme.primaryOrange.withValues(
                                        alpha: 0.14,
                                      ),
                                      child: _buildDriverOrVehiclePhoto(
                                        size: 62,
                                        iconSize: 30,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                _driverName(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? AppTheme.grey800
                                                    : AppTheme.grey100,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.star_rounded,
                                                    size: 14,
                                                    color:
                                                        AppTheme.primaryOrange,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    ratingText,
                                                    style: GoogleFonts.poppins(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          _vehicleLabel(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.poppins(
                                            fontSize: 13,
                                            color: isDark
                                                ? AppTheme.darkTextSecondary
                                                : AppTheme.grey700,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _distanceLabel(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.poppins(
                                            fontSize: 12,
                                            color: AppTheme.primaryOrange,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              RideChatButton(
                                onTap: _openRideChat,
                                unreadCount: _chatUnreadCount,
                                label: 'Message au chauffeur',
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.tonalIcon(
                                      onPressed: _onSOS,
                                      icon: const Icon(Icons.emergency_rounded),
                                      label: const Text('SOS'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppTheme.errorRed
                                            .withValues(alpha: 0.12),
                                        foregroundColor: AppTheme.errorRed,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      color: isDark
                                          ? AppTheme.darkBorder
                                          : AppTheme.grey200,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Tarif estimé',
                                            style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              letterSpacing: 0.5,
                                              color: isDark
                                                  ? AppTheme.darkTextTertiary
                                                  : AppTheme.grey500,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          fareWidget,
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _isCancelling
                                          ? null
                                          : _cancelCurrentRide,
                                      child: _isCancelling
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : Text(
                                              'Annuler la course',
                                              style: GoogleFonts.poppins(
                                                color: AppTheme.errorRed,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                        .animate()
                        .fadeIn(duration: 280.ms)
                        .slideY(begin: 0.15, end: 0),
            ),
          ],
        ),
      ),
    );
  }
}
