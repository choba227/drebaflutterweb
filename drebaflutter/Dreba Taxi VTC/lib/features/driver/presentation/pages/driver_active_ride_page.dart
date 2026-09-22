import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/services/client_scoring_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/ride_completion_service.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/services/security_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/booking_estimate_helper.dart';
import '../../../../core/utils/booking_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/services/dreba_navigation_service.dart';
import '../../../../core/widgets/driver/navigation_app_picker_sheet.dart';
import '../../../../core/widgets/ride_phase_status_banner.dart';
import '../../../../core/widgets/ride_timeline_stepper.dart';
import '../../../../core/widgets/ride_chat_sheet.dart';
import '../../../../core/widgets/ride_chat_fab.dart';
import '../../../../core/widgets/ride_chat_in_app_listener.dart';
import '../../../../core/widgets/ride_in_app_toast.dart';
import '../../../../core/widgets/driver/client_reliability_badge.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/utils/route_progress_helper.dart';
import '../../../../core/utils/vehicle_motion_engine.dart';
import '../../../reservation/presentation/widgets/cancel_booking_dialog.dart';
import '../widgets/driver_ride_dispute_sheet.dart';
import 'driver_in_app_navigation_page.dart';

/// Seuils de distance pour les boutons (en mètres).
const double _kNearPickupMeters =
    500.0; // "Je suis arrivé" actif à 500 m du pickup (tolérance GPS)
const double _kNearDestinationMeters =
    50.0; // "Terminer" / "Arrivé à destination" à 50 m

/// Page de course active côté chauffeur : itinéraire (médiane), guidage, boutons cohérents.
/// - Phase driver_approaching : itinéraire chauffeur → pickup ; bouton "Je suis là" quand ≤500 m du pickup.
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
  /// Évite de relancer getClient à chaque snapshot booking (pickup / destination).
  String? _clientDetailsRequestedId;
  final ValueNotifier<Position?> _driverPositionNotifier =
      ValueNotifier<Position?>(null);
  bool _isUpdating = false;
  bool _exitScheduled = false;
  String? _sessionDriverId;
  bool _isCancelling = false;
  Timer? _locationTimer;
  Timer? _autoCollapsePanelsTimer;
  bool _isDisposed = false;
  int _chatUnreadCount = 0;
  bool _chatSheetOpen = false;
  RideChatInAppListener? _chatListener;
  bool _topInfoCollapsed = false;
  bool _actionPanelCollapsed = false;
  /// Auto-rétraction unique : 30 s à l'arrivée (ou changement de phase).
  /// Après, les modals restent ouverts jusqu'à un "Masquer" manuel.
  bool _autoCollapseArmed = true;
  static const Duration _autoCollapseDelay = Duration(seconds: 30);

  /// Points de la route pour la médiane (évite recalcul à chaque frame).
  List<LatLng>? _routePoints;

  /// Durée et distance de la dernière route calculée (pour affichage ETA).
  double? _lastRouteDurationSeconds;
  double? _lastRouteDistanceMeters;

  /// Throttle: recalcul itinéraire max toutes les 25 s (évite plantages/lag).
  DateTime? _lastRouteUpdate;
  static const Duration _routeUpdateThrottle = Duration(seconds: 25);

  /// Évite mises à jour Firestore si déplacement trop faible.
  Position? _lastWrittenPosition;
  static const double _minPublishDistanceMeters = 6;
  static const double _maxAccuracyMeters = 35;

  /// Lissage local du marqueur chauffeur (dead reckoning).
  final VehicleMotionEngine _motionEngine = VehicleMotionEngine();
  final ValueNotifier<int> _motionTick = ValueNotifier<int>(0);
  DateTime? _lastMotionUiAt;

  /// Throttle setState : évite rebuild à chaque écriture position (réduit lag/plantage).
  DateTime? _lastBookingSetState;
  static const Duration _bookingSetStateThrottle = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    DriverIconHelper.preloadMapIcons().then((_) {
      if (!_isDisposed && mounted) setState(() {});
    });
    _motionEngine.bindOnTick(() {
      if (_isDisposed) return;
      final now = DateTime.now();
      if (_lastMotionUiAt != null &&
          now.difference(_lastMotionUiAt!) <
              const Duration(milliseconds: 125)) {
        return;
      }
      _lastMotionUiAt = now;
      _motionTick.value++;
    });
    _loadDriverPosition();
    SessionService.getDriverId().then((id) {
      if (_isDisposed || !mounted) return;
      _sessionDriverId = id;
      _leaveIfBookingNoLongerMine(_booking);
    });
    _bookingSubscription = _firestore.watchBooking(widget.bookingId).listen((
      b,
    ) {
      if (_isDisposed || !mounted) return;
      if (_leaveIfBookingNoLongerMine(b)) return;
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
        if (statusChanged) {
          _topInfoCollapsed = false;
          _actionPanelCollapsed = false;
          _autoCollapseArmed = true;
          _scheduleAutoCollapsePanels();
        }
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
      if (clientId != null &&
          clientId != _clientDetailsId &&
          clientId != _clientDetailsRequestedId) {
        Future.microtask(() => _loadClientDetails(clientId));
      }
    });
    _locationTimer = Timer.periodic(const Duration(seconds: 4), (_) {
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
        if (delta > 0 && !_chatSheetOpen) {
          RideInAppToast.showChatMessage(
            context,
            message: delta == 1
                ? 'Nouveau message du client'
                : '$delta nouveaux messages du client',
            onOpen: _openRideChat,
          );
        }
      },
    )..start();
    _scheduleAutoCollapsePanels();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _bookingSubscription?.cancel();
    _bookingSubscription = null;
    _locationTimer?.cancel();
    _locationTimer = null;
    _autoCollapsePanelsTimer?.cancel();
    _autoCollapsePanelsTimer = null;
    _chatListener?.dispose();
    _chatListener = null;
    _motionEngine.dispose();
    _motionTick.dispose();
    _driverPositionNotifier.dispose();
    super.dispose();
  }

  void _scheduleAutoCollapsePanels() {
    if (!_autoCollapseArmed) return;
    _autoCollapsePanelsTimer?.cancel();
    _autoCollapsePanelsTimer = Timer(_autoCollapseDelay, () {
      if (_isDisposed || !mounted || !_autoCollapseArmed) return;
      setState(() {
        _topInfoCollapsed = true;
        _actionPanelCollapsed = true;
        _autoCollapseArmed = false;
      });
    });
  }

  void _collapseTopInfo() {
    setState(() => _topInfoCollapsed = true);
    // Si les deux sont déjà masqués manuellement, on désarme l'auto.
    if (_actionPanelCollapsed) {
      _autoCollapsePanelsTimer?.cancel();
      _autoCollapseArmed = false;
    }
  }

  void _collapseActionPanel() {
    setState(() => _actionPanelCollapsed = true);
    if (_topInfoCollapsed) {
      _autoCollapsePanelsTimer?.cancel();
      _autoCollapseArmed = false;
    }
  }

  void _expandTopInfo() {
    HapticFeedbackHelper.light();
    // Réouverture manuelle : le modal reste ouvert (pas d'auto-rétraction).
    _autoCollapsePanelsTimer?.cancel();
    _autoCollapseArmed = false;
    setState(() => _topInfoCollapsed = false);
  }

  void _expandActionPanel() {
    HapticFeedbackHelper.light();
    _autoCollapsePanelsTimer?.cancel();
    _autoCollapseArmed = false;
    setState(() => _actionPanelCollapsed = false);
  }

  Future<void> _loadDriverPosition() async {
    try {
      final pos = await LocationService.getCurrentPosition(
        mode: LocationPrecisionMode.tracking,
        lightweight: true,
      );
      if (_isDisposed || !mounted || pos == null) return;
      _driverPositionNotifier.value = pos;
      _motionEngine.onGpsUpdate(
        LatLng(pos.latitude, pos.longitude),
        heading: pos.heading >= 0 ? pos.heading : null,
        speedKmh: pos.speed >= 0 ? pos.speed * 3.6 : null,
      );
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
    if (clientId == _clientDetailsId || clientId == _clientDetailsRequestedId) {
      return;
    }
    _clientDetailsRequestedId = clientId;
    // Précharge le score une seule fois (cache session) pour le badge panneau Infos.
    unawaited(ClientScoringService().calculateClientScore(clientId));
    try {
      final client = await _firestore.getClient(clientId);
      if (_isDisposed || !mounted) return;
      if (_clientDetailsId == clientId) return;
      setState(() {
        _clientDetails = client;
        _clientDetailsId = clientId;
      });
    } catch (_) {
      // Marquer comme tenté pour ne pas spammer Firestore à chaque update GPS.
      _clientDetailsId ??= clientId;
    }
  }

  bool _leaveIfBookingNoLongerMine(Booking? booking) {
    if (_exitScheduled || _isDisposed) return _exitScheduled;
    final mine = _sessionDriverId;
    if (mine == null || mine.isEmpty || booking == null) return false;
    if (BookingNavigationHelper.isAssignedToDriver(booking, mine)) {
      return false;
    }
    if ((booking.driverId ?? '').trim().isEmpty) return false;
    _exitScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cette course a été réattribuée à un autre chauffeur.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      context.go('/driver-dashboard?tab=0');
    });
    return true;
  }

  Future<void> _updateDriverLocation() async {
    if (_isDisposed || _booking == null) return;
    if (_sessionDriverId != null &&
        !BookingNavigationHelper.isAssignedToDriver(
          _booking,
          _sessionDriverId,
        )) {
      return;
    }
    try {
      final pos = await LocationService.getCurrentPosition(
        mode: LocationPrecisionMode.tracking,
        lightweight: true,
      );
      if (_isDisposed ||
          !mounted ||
          pos == null ||
          _booking?.driverId == null) {
        return;
      }
      // Filtre précision : ignorer les fixes trop bruités.
      if (pos.accuracy > _maxAccuracyMeters) {
        return;
      }

      _motionEngine.onGpsUpdate(
        LatLng(pos.latitude, pos.longitude),
        heading: pos.heading >= 0 ? pos.heading : null,
        speedKmh: pos.speed >= 0 ? pos.speed * 3.6 : null,
      );

      final distM = _lastWrittenPosition != null
          ? RouteService.calculateDistance(
              _lastWrittenPosition!.latitude,
              _lastWrittenPosition!.longitude,
              pos.latitude,
              pos.longitude,
            )
          : 999.0;
      if (distM >= _minPublishDistanceMeters) {
        _lastWrittenPosition = pos;
        await _firestore.updateDriverLocationOnBooking(
          bookingId: widget.bookingId,
          lat: pos.latitude,
          lng: pos.longitude,
          heading: pos.heading >= 0 ? pos.heading : null,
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
        : (_motionEngine.displayPosition ?? _getPickupLatLng());
    final status = _booking?.rideStatus ?? 'driver_approaching';
    final label = (status == 'driver_approaching' ||
            status == 'arrived' ||
            status == 'driver_arrived')
        ? 'Prise en charge'
        : 'Destination';

    if (DrebaNavigationService.isPlatformSupported) {
      if (!mounted || _isDisposed) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DriverInAppNavigationPage(
            target: target,
            destinationLabel: label,
            bookingId: widget.bookingId,
            origin: origin,
          ),
        ),
      );
      return;
    }
    await _openExternalNavigation(target);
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
    ScaffoldMessenger.of(context).clearSnackBars();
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
          'En cas d\'annulation, la commission est remboursée selon la politique en vigueur. '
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
            'Course annulée. Vérifiez la notification pour le détail de la commission remboursée/retenue.',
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
          content: Text(
            'Course terminée — paiement enregistré',
          ),
          backgroundColor: AppTheme.accentGold,
        ),
      );
      if (!_exitScheduled) {
        _exitScheduled = true;
        context.go('/driver-dashboard?tab=0');
      }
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
      if (!_exitScheduled) {
        _exitScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isDisposed) {
            context.go('/driver-dashboard?tab=0');
          }
        });
      }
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
              icon: const Icon(
                Icons.emergency_rounded,
                color: AppTheme.errorRed,
              ),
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
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: _topInfoCollapsed
                  ? Padding(
                      key: const ValueKey('driver-top-collapsed'),
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                      child: Row(
                        children: [
                          const Spacer(),
                          _DriverMiniPillButton(
                            icon: Icons.unfold_more_rounded,
                            label: 'Infos',
                            onTap: _expandTopInfo,
                          ),
                        ],
                      ),
                    )
                  : Container(
                      key: const ValueKey('driver-top-expanded'),
                      margin: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).dividerColor.withValues(
                            alpha: 0.35,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: AppTheme.accentGold
                                    .withValues(alpha: 0.15),
                                backgroundImage:
                                    (_clientDetails?.profilePhotoUrl != null &&
                                        _clientDetails!
                                            .profilePhotoUrl!
                                            .isNotEmpty)
                                    ? NetworkImage(
                                        _clientDetails!.profilePhotoUrl!,
                                      )
                                    : null,
                                child:
                                    (_clientDetails?.profilePhotoUrl == null ||
                                        _clientDetails!
                                            .profilePhotoUrl!
                                            .isEmpty)
                                    ? const Icon(
                                        Icons.person_rounded,
                                        size: 18,
                                        color: AppTheme.accentGold,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _clientDetails != null
                                          ? _clientDetails!.fullName
                                          : (_booking
                                                        ?.clientName
                                                        ?.trim()
                                                        .isNotEmpty ==
                                                    true
                                                ? _booking!.clientName!
                                                : 'Client'),
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if ((_clientIdFromBooking(_booking) ?? '')
                                        .isNotEmpty)
                                      ClientReliabilityBadge(
                                        clientId:
                                            _clientIdFromBooking(_booking),
                                        clientName: _clientDetails?.fullName ??
                                            _booking?.clientName,
                                        compact: true,
                                        // Nom déjà affiché juste au-dessus.
                                        showName: false,
                                      ),
                                  ],
                                ),
                              ),
                              RideChatButton(
                                onTap: _openRideChat,
                                unreadCount: _chatUnreadCount,
                                compact: true,
                                label: 'Msg',
                              ),
                              const SizedBox(width: 6),
                              _DriverMiniPillButton(
                                icon: Icons.expand_less_rounded,
                                label: 'Masquer',
                                emphasized: true,
                                onTap: () {
                                  HapticFeedbackHelper.light();
                                  _collapseTopInfo();
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          RideTimelineStepper(
                            variant: RideTimelineVariant.driver,
                            bookingStatus: _booking?.status ?? 'accepted',
                            rideStatus: status,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
            ),
            Expanded(
              child: RepaintBoundary(
                child: ValueListenableBuilder<int>(
                  valueListenable: _motionTick,
                  builder: (context, _, __) {
                    return ValueListenableBuilder<Position?>(
                      valueListenable: _driverPositionNotifier,
                      builder: (context, driverPos, _) {
                        final smooth = _motionEngine.displayPosition;
                        final display = smooth ??
                            (driverPos != null
                                ? LatLng(
                                    driverPos.latitude,
                                    driverPos.longitude,
                                  )
                                : null);
                        final heading = _motionEngine.displayHeading;
                        final driverMarker = display != null
                            ? Marker(
                                markerId: const MarkerId('driver'),
                                position: display,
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
                                rotation: heading,
                                zIndexInt: 5,
                              )
                            : null;
                        final fullRoute =
                            (_routePoints != null && _routePoints!.length >= 3)
                                ? _routePoints!
                                : null;
                        final progressiveRoute = (fullRoute != null &&
                                display != null)
                            ? RouteProgressHelper.remainingPolyline(
                                fullRoute,
                                display,
                              )
                            : fullRoute;
                        return ModernMapWidget(
                          pickupLocation: pickup,
                          destinationLocation: dest,
                          initialLat: pickup?.latitude ?? 13.5127,
                          initialLng: pickup?.longitude ?? 2.1124,
                          showMyLocationButton: true,
                          showZoomControls: true,
                          followCamera: display != null,
                          followTarget: display,
                          followBearing: heading,
                          routePointsForAnimation: progressiveRoute,
                          customMarkers: driverMarker != null
                              ? [driverMarker]
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            ValueListenableBuilder<Position?>(
              valueListenable: _driverPositionNotifier,
              builder: (context, driverPos, _) {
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
    const double panelPadH = 12;
    const double panelPadV = 8;
    const double btnH = 42.0;
    const double iconSz = 18.0;
    const double bodySz = 12.5;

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
    if (_actionPanelCollapsed) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          panelPadH,
          0,
          panelPadH,
          MediaQuery.of(context).padding.bottom + 6,
        ),
        child: Row(
          children: [
            const Spacer(),
            _DriverMiniPillButton(
              icon: Icons.unfold_more_rounded,
              label: 'Actions',
              onTap: _expandActionPanel,
            ),
          ],
        ),
      );
    }

    final surfaceColor = Theme.of(context).colorScheme.surface;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.22,
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(
          panelPadH,
          panelPadV,
          panelPadH,
          MediaQuery.of(context).padding.bottom + panelPadV,
        ),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: RidePhaseStatusBanner(
                      rideStatus: status,
                      forDriver: true,
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _DriverMiniPillButton(
                    icon: Icons.expand_less_rounded,
                    label: 'Masquer',
                    emphasized: true,
                    onTap: () {
                      HapticFeedbackHelper.light();
                      _collapseActionPanel();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_booking?.pickupAddress != null)
                _buildAddressRow(
                  Icons.trip_origin,
                  _booking!.pickupAddress,
                  iconSz,
                  bodySz,
                ),
              if (_booking?.destinationAddress != null) ...[
                const SizedBox(height: 4),
                _buildAddressRow(
                  Icons.location_on,
                  _booking!.destinationAddress!,
                  iconSz,
                  bodySz,
                ),
              ],
              if ((status == 'driver_approaching' || status.isEmpty) &&
                  (distanceToPickup != null ||
                      _lastRouteDurationSeconds != null)) ...[
                const SizedBox(height: 4),
                _buildDistanceEtaRow(
                  distanceMeters: distanceToPickup ?? _lastRouteDistanceMeters,
                  durationSeconds: _lastRouteDurationSeconds,
                  label: 'jusqu\'au pickup',
                  bodySize: bodySz,
                ),
              ],
              if ((status == 'en_route' || status == 'departed') &&
                  (distanceToDest != null ||
                      _lastRouteDurationSeconds != null)) ...[
                const SizedBox(height: 4),
                _buildDistanceEtaRow(
                  distanceMeters: distanceToDest ?? _lastRouteDistanceMeters,
                  durationSeconds: _lastRouteDurationSeconds,
                  label: 'jusqu\'à la destination',
                  bodySize: bodySz,
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  if ((status == 'driver_approaching' || status.isEmpty) &&
                      nextTarget != null)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating
                            ? null
                            : () => _openNavigation(nextTarget),
                        icon: const Icon(Icons.navigation_rounded, size: iconSz),
                        label: Text(
                          'GPS',
                          style: GoogleFonts.poppins(
                            fontSize: bodySz,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentGold,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          minimumSize: const Size(0, btnH),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  if ((status == 'driver_approaching' || status.isEmpty) &&
                      nextTarget != null)
                    const SizedBox(width: 8),
                  if (status == 'driver_approaching' || status.isEmpty)
                    Expanded(
                      flex: nearPickup ? 1 : 2,
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating
                            ? null
                            : (nearPickup ? _onArrivedAtPickup : null),
                        icon: _isUpdating
                            ? const SizedBox(
                                width: iconSz,
                                height: iconSz,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle, size: iconSz + 2),
                        label: Text(
                          _isUpdating
                              ? '...'
                              : (nearPickup ? 'Je suis arrivé' : 'Approchez…'),
                          style: GoogleFonts.poppins(
                            fontSize: bodySz,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: nearPickup
                              ? AppTheme.primaryGreen
                              : AppTheme.grey400,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 8,
                          ),
                          minimumSize: const Size(0, btnH),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  if (_isAtPickupPhase(status))
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating ? null : _onStartRide,
                        icon: _isUpdating
                            ? const SizedBox(
                                width: iconSz,
                                height: iconSz,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.play_arrow, size: iconSz + 2),
                        label: Text(
                          _isUpdating ? '...' : 'Démarrer la course',
                          style: GoogleFonts.poppins(
                            fontSize: bodySz,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentGold,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          minimumSize: const Size(0, btnH),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                          icon: const Icon(
                            Icons.navigation_rounded,
                            size: iconSz,
                          ),
                          label: Text(
                            'GPS',
                            style: GoogleFonts.poppins(
                              fontSize: bodySz,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.accentGold,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            minimumSize: const Size(0, btnH),
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    if (nextTarget != null && showArrivedAtDest)
                      const SizedBox(width: 8),
                    if (showArrivedAtDest)
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: _isUpdating
                              ? null
                              : _onArrivedAtDestination,
                          icon: _isUpdating
                              ? const SizedBox(
                                  width: iconSz,
                                  height: iconSz,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.flag, size: iconSz + 2),
                          label: Text(
                            _isUpdating ? '...' : 'Arrivé à destination',
                            style: GoogleFonts.poppins(
                              fontSize: bodySz,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 8,
                            ),
                            minimumSize: const Size(0, btnH),
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
              if (showTerminer) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: _isUpdating
                      ? null
                      : () async {
                          HapticFeedbackHelper.selection();
                          final driverId =
                              _booking?.driverId ??
                              await SessionService.getDriverId();
                          if (!mounted ||
                              driverId == null ||
                              driverId.isEmpty) {
                            return;
                          }
                          await showDriverRideDisputeSheet(
                            context: context,
                            bookingId: widget.bookingId,
                            driverId: driverId,
                          );
                        },
                  icon: const Icon(
                    Icons.flag_outlined,
                    size: 16,
                    color: AppTheme.primaryOrange,
                  ),
                  label: Text(
                    'Signaler un problème',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating ? null : _onCompleteRide,
                    icon: _isUpdating
                        ? const SizedBox(
                            width: iconSz,
                            height: iconSz,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.check_circle_outline,
                            size: iconSz + 2,
                          ),
                    label: Text(
                      _isUpdating
                          ? 'Finalisation...'
                          : 'Terminer la course',
                      style: GoogleFonts.poppins(
                        fontSize: bodySz,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentGold,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size(0, btnH),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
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
    final sp = 6.0;
    return Row(
      children: [
        Icon(Icons.schedule, size: bodySize + 1, color: AppTheme.accentGold),
        SizedBox(width: sp),
        Expanded(
          child: Text(
            '${km.toStringAsFixed(1)} km • ~$etaMin min $label',
            style: GoogleFonts.poppins(
              fontSize: bodySize,
              color: AppTheme.grey600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
    final sz = iconSz ?? 16;
    final fs = bodySz ?? 12.5;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: sz, color: AppTheme.accentGold),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            address,
            style: GoogleFonts.poppins(
              fontSize: fs,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            maxLines: 1,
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
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = emphasized
        ? AppTheme.accentGold.withValues(alpha: 0.16)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.9);
    final fg = emphasized
        ? AppTheme.accentGold
        : theme.colorScheme.onSurfaceVariant;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
