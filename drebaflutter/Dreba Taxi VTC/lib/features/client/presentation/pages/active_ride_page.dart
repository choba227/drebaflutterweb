import 'dart:async';
import 'dart:ui';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/models/driver_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/services/sentry_monitoring_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/models/ride_invoice_model.dart';
import '../../../../core/services/client_outstanding_service.dart';
import '../../../../core/services/ride_completion_service.dart';
import '../../../../core/widgets/ride_invoice_breakdown_widget.dart';
import '../../../../core/widgets/ride_receipt_export.dart';
import '../../../../core/services/route_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/security_service.dart';
import '../../../../core/services/ride_sharing_service.dart';
import '../../../../core/services/client_favorite_drivers_service.dart';
import '../../../../core/services/deep_link_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/booking_estimate_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/widgets/qr_code_scanner_widget.dart';
import '../../../../core/utils/driver_icon_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/services/payment_service.dart';
import '../../../../core/services/driver_scoring_service.dart';
import '../../../../core/widgets/connectivity_banner.dart';
import '../../../../core/widgets/ride_contact_card.dart';
import '../../../../core/widgets/ride_phase_status_banner.dart';
import '../../../../core/widgets/ride_timeline_stepper.dart';
import '../../../../core/widgets/client_booking_fare_display.dart';
import '../../../../core/widgets/ride_chat_sheet.dart';
import '../../../../core/widgets/ride_chat_fab.dart';
import '../../../../core/widgets/ride_chat_in_app_listener.dart';
import '../../../../core/widgets/skeleton_loading.dart';
import '../../../../core/utils/map_uber_style_helper.dart';
import '../../../reservation/presentation/widgets/rate_ride_dialog.dart';
import '../../../reservation/presentation/widgets/report_driver_dialog.dart';
import '../../../reservation/presentation/widgets/cancel_booking_dialog.dart';
import '../../../../core/utils/locked_price_helper.dart';
import '../../../../core/utils/booking_navigation_helper.dart';
import '../../../../core/services/app_analytics_service.dart';
import 'client_driver_waiting_page.dart';

/// Étapes fin de course : arrivée → paiement → remerciement.
enum _EndOfRideStage { summary, payment, thanks }

/// Page course client unifiée : pré-pickup, en course, fin de course.
class ActiveRidePage extends StatefulWidget {
  final String bookingId;

  const ActiveRidePage({super.key, required this.bookingId});

  @override
  State<ActiveRidePage> createState() => _ActiveRidePageState();
}

class _ActiveRidePageState extends State<ActiveRidePage> {
  final _firestore = FirestoreService();
  final _securityService = SecurityService();
  final _rideSharingService = RideSharingService();
  Booking? _booking;
  Driver? _driverDetails;
  String? _driverDetailsId;
  double? _driverRating;
  bool _isLoadingDriverDetails = false;
  Position? _clientPosition;
  bool _isCompleting = false;
  bool _isCancelling = false;
  bool _externalPaymentPendingConfirmation = false;
  double? _tipAmount;
  int? _rating;
  bool _ratingDialogShown = false;
  _EndOfRideStage _endOfRideStage = _EndOfRideStage.summary;
  double? _completedFinalPrice;
  double _outstandingTotal = 0;
  List<Map<String, dynamic>> _outstandingLines = [];
  final TextEditingController _successCommentController =
      TextEditingController();

  /// Mode de paiement choisi en fin de course (null = garder celui de la réservation)
  String? _selectedPaymentMethodAtEnd;

  /// Carte chauffeur : visible par défaut, le client peut la fermer
  bool _driverCardVisible = true;

  /// Panneau haut (driver + status) rétracté pour libérer la carte
  bool _topPanelCollapsed = false;

  /// Panneau bas (sécurité / fin de course) rétracté pour libérer la carte
  bool _bottomPanelCollapsed = false;
  bool _isDisposed = false;

  /// Pour afficher une notification in-app au changement de statut (chauffeur arrive, arrivé à destination).
  String? _previousRideStatus;

  /// Connexion réseau : désactive « Terminer la course » si offline.
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  /// ETA depuis l'API Directions (throttle 30 s).
  double? _etaApiKm;
  int? _etaApiMinutes;
  DateTime? _lastEtaApiCallTime;
  static const Duration _etaApiThrottle = Duration(seconds: 30);
  String? _queuedDriverDetailsId;
  bool _etaRefreshQueued = false;

  /// Itinéraire Google départ → destination (si absent du booking).
  List<LatLng>? _tripRoutePoints;
  String? _tripRouteCacheKey;

  /// Messages non lus (chat fermé).
  int _chatUnreadCount = 0;
  bool _chatSheetOpen = false;
  RideChatInAppListener? _chatListener;

  /// Throttle : évite rebuild complet à chaque mise à jour position chauffeur (réduit lag/plantage).
  StreamSubscription<Booking?>? _bookingSubscription;
  Booking? _pendingBooking;
  Timer? _rebuildThrottleTimer;
  Timer? _autoCollapseTopPanelTimer;
  static const Duration _rebuildThrottleDuration = Duration(milliseconds: 1500);

  @override
  void initState() {
    super.initState();
    DriverIconHelper.preloadMapIcons().then((_) {
      if (!_isDisposed && mounted) setState(() {});
    });
    MapUberStyleHelper.preload().then((_) {
      if (!_isDisposed && mounted) setState(() {});
    });
    _loadClientPosition();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      results,
    ) {
      if (_isDisposed || !mounted) return;
      final offline =
          results.isNotEmpty &&
          results.every((r) => r == ConnectivityResult.none);
      if (offline != _isOffline) setState(() => _isOffline = offline);
    });
    Connectivity().checkConnectivity().then((results) {
      if (_isDisposed || !mounted) return;
      final offline =
          results.isNotEmpty &&
          results.every((r) => r == ConnectivityResult.none);
      if (offline != _isOffline) setState(() => _isOffline = offline);
    });
    _bookingSubscription = _firestore
        .watchBooking(widget.bookingId)
        .listen(_onBookingUpdate);
    unawaited(
      SentryMonitoringService.activeRideOpened(
        bookingId: widget.bookingId,
        role: 'client',
      ),
    );
    _chatListener = RideChatInAppListener(
      firestore: _firestore,
      bookingId: widget.bookingId,
      ownRole: 'client',
      isChatOpen: () => _chatSheetOpen,
      onUnreadChanged: (delta) {
        if (!mounted) return;
        setState(() => _chatUnreadCount += delta);
      },
    )..start();
    _scheduleAutoCollapseTopPanel();
  }

  void _scheduleAutoCollapseTopPanel() {
    _autoCollapseTopPanelTimer?.cancel();
    _autoCollapseTopPanelTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || _topPanelCollapsed) return;
      setState(() => _topPanelCollapsed = true);
    });
  }

  Future<void> _ensureTripRoutePolyline() async {
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    if (pickup == null || dest == null) return;

    final stored = _booking?.routeCoordinates;
    if (stored != null && stored.length >= 3) {
      final points = stored
          .map((c) => LatLng(c[0], c[1]))
          .toList(growable: false);
      if (mounted) setState(() => _tripRoutePoints = points);
      return;
    }

    final cacheKey =
        '${pickup.latitude}_${pickup.longitude}_${dest.latitude}_${dest.longitude}';
    if (_tripRouteCacheKey == cacheKey && _tripRoutePoints != null) return;
    _tripRouteCacheKey = cacheKey;

    final result = await RouteService.calculateRoute(
      startLat: pickup.latitude,
      startLng: pickup.longitude,
      endLat: dest.latitude,
      endLng: dest.longitude,
    );
    if (_isDisposed || !mounted) return;
    setState(() => _tripRoutePoints = RouteService.latLngPolyline(result));
  }

  /// Prix contractuel (verrouillé à l'acceptation) — identique à la clôture.
  double _contractRideFare() {
    final booking = _booking;
    if (booking == null) return 0;
    return LockedPriceHelper.contractPrice(booking) ??
        booking.estimatedPrice ??
        0;
  }

  Widget _buildLockedPriceAssuranceBanner() {
    final booking = _booking;
    if (booking == null) return const SizedBox.shrink();
    final contract = LockedPriceHelper.contractPrice(booking);
    if (contract == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.successGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.successGreen.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.lock_outline,
            size: 18,
            color: AppTheme.successGreen,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Prix confirmé : ${contract.toStringAsFixed(0)} FCFA — inchangé à la fin de course',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.successGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onBookingUpdate(Booking? booking) {
    if (_isDisposed || !mounted) return;
    if (booking == null) {
      _rebuildThrottleTimer?.cancel();
      _rebuildThrottleTimer = null;
      setState(() => _booking = null);
      return;
    }
    final prevStatus = _booking?.rideStatus ?? '';
    final newStatus = booking.rideStatus ?? 'driver_approaching';
    final statusChanged = prevStatus != newStatus;
    if (statusChanged || _booking == null) {
      _rebuildThrottleTimer?.cancel();
      _rebuildThrottleTimer = null;
      _applyBookingUpdate(booking);
      return;
    }
    _pendingBooking = booking;
    if (_rebuildThrottleTimer == null || !_rebuildThrottleTimer!.isActive) {
      _rebuildThrottleTimer = Timer(_rebuildThrottleDuration, () {
        _rebuildThrottleTimer = null;
        if (!_isDisposed && mounted && _pendingBooking != null) {
          _applyBookingUpdate(_pendingBooking!);
        }
      });
    }
  }

  void _applyBookingUpdate(Booking booking) {
    if (_isDisposed || !mounted) return;
    final prevStatus = _booking?.rideStatus ?? '';
    final newStatus = booking.rideStatus ?? 'driver_approaching';
    setState(() {
      _booking = booking;
      if (newStatus == 'arrived_destination') {
        _endOfRideStage = _EndOfRideStage.summary;
        _externalPaymentPendingConfirmation = false;
      } else if (newStatus == 'en_route' ||
          newStatus == 'departed' ||
          newStatus == 'driver_approaching') {
        _endOfRideStage = _EndOfRideStage.summary;
        _externalPaymentPendingConfirmation = false;
      }
    });
    unawaited(_ensureTripRoutePolyline());
    final clientId = booking.clientId ?? '';
    if (clientId.isNotEmpty &&
        (newStatus == 'arrived_destination' ||
            booking.status == 'in_progress')) {
      _loadOutstandingPreview(clientId);
    }
    if (prevStatus != newStatus) {
      _previousRideStatus = newStatus;
      AppAnalyticsService.logRidePhase(
        phase: newStatus,
        bookingId: widget.bookingId,
      );
      if (newStatus == 'arrived_destination') {
        AppAnalyticsService.logEndOfRideStep(
          step: 'summary',
          bookingId: widget.bookingId,
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isDisposed || !mounted) return;
        if (newStatus == 'arrived' || newStatus == 'driver_arrived') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Votre chauffeur est arrivé !'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.primaryGreen,
            ),
          );
        } else if (newStatus == 'en_route' || newStatus == 'departed') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Le chauffeur est en route vers la destination.'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
        } else if (newStatus == 'arrived_destination') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Vous êtes arrivé à destination.'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
        }
        if (mounted)
          setState(() {
            _etaApiKm = null;
            _etaApiMinutes = null;
          });
      });
    }
    final driverId = booking.driverId;
    if (driverId != null &&
        driverId.isNotEmpty &&
        driverId != _driverDetailsId &&
        driverId != _queuedDriverDetailsId) {
      _queuedDriverDetailsId = driverId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isDisposed || !mounted) return;
        _queuedDriverDetailsId = null;
        _loadDriverDetails(driverId);
      });
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _bookingSubscription?.cancel();
    _bookingSubscription = null;
    _rebuildThrottleTimer?.cancel();
    _rebuildThrottleTimer = null;
    _autoCollapseTopPanelTimer?.cancel();
    _autoCollapseTopPanelTimer = null;
    _chatListener?.dispose();
    _chatListener = null;
    _successCommentController.dispose();
    super.dispose();
  }

  Future<void> _loadClientPosition() async {
    try {
      final pos = await LocationService.getCurrentPosition();
      if (mounted) setState(() => _clientPosition = pos);
    } catch (_) {}
  }

  Future<void> _loadDriverDetails(String driverId) async {
    if (_isLoadingDriverDetails || _driverDetailsId == driverId) return;
    if (mounted) setState(() => _isLoadingDriverDetails = true);
    try {
      final driver = await _firestore.getDriver(driverId);
      if (mounted) {
        setState(() {
          _driverDetails = driver;
          _driverDetailsId = driverId;
        });
      }
      final stats = await DriverScoringService().getDriverStats(driverId);
      final rating = (stats['rating'] as num?)?.toDouble();
      if (mounted && rating != null && rating > 0) {
        setState(() => _driverRating = rating);
      }
    } finally {
      if (mounted) setState(() => _isLoadingDriverDetails = false);
    }
  }

  /// Scanne le QR code du chauffeur pour paiement NITA ou AMANA
  Future<String?> _scanQrCode(String paymentMethod) async {
    String? scannedQrCode;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => QrCodeScannerWidget(
        paymentMethod: paymentMethod,
        onScanned: (qrCode) {
          scannedQrCode = qrCode;
          Navigator.of(context).pop();
        },
        onCancel: () {
          Navigator.of(context).pop();
        },
      ),
    );

    return scannedQrCode;
  }

  LatLng? _getPickupLatLng() {
    final loc = _booking?.pickupLocation;
    if (loc == null) return null;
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
    if (loc == null) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  LatLng? _getDriverLatLng() {
    final loc = _booking?.driverLocation;
    if (loc == null) return null;
    final lat = loc['lat'] ?? loc['latitude'];
    final lng = loc['lng'] ?? loc['longitude'] ?? loc['lon'];
    if (lat == null || lng == null) return null;
    return LatLng(
      (lat is num) ? lat.toDouble() : 0,
      (lng is num) ? lng.toDouble() : 0,
    );
  }

  Future<void> _refreshEtaFromApi(String rideStatus) async {
    if (_isDisposed || !mounted || _booking == null) return;
    if (_lastEtaApiCallTime != null &&
        DateTime.now().difference(_lastEtaApiCallTime!) < _etaApiThrottle)
      return;
    final driver = _getDriverLatLng();
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    double? startLat;
    double? startLng;
    double? endLat;
    double? endLng;
    if (driver == null) return;
    if (rideStatus == 'driver_approaching' && pickup != null) {
      startLat = driver.latitude;
      startLng = driver.longitude;
      endLat = pickup.latitude;
      endLng = pickup.longitude;
    } else if ((rideStatus == 'en_route' || rideStatus == 'departed') &&
        dest != null) {
      startLat = driver.latitude;
      startLng = driver.longitude;
      endLat = dest.latitude;
      endLng = dest.longitude;
    }
    if (startLat == null ||
        startLng == null ||
        endLat == null ||
        endLng == null)
      return;
    _lastEtaApiCallTime = DateTime.now();
    try {
      final result = await RouteService.calculateRoute(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
      );
      if (_isDisposed || !mounted) return;
      final dist = (result?['distance'] as num?)?.toDouble();
      final dur = (result?['duration'] as num?)?.toDouble();
      if (dist != null && dur != null) {
        setState(() {
          _etaApiKm = dist / 1000;
          _etaApiMinutes = (dur / 60).ceil().clamp(1, 999);
        });
      }
    } catch (_) {}
  }

  String _rideStatusLabel(String? status) =>
      RidePhaseStatusBanner.phaseLabel(status, forDriver: false);

  void _onSOS() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SOS - Urgence'),
        content: const Text(
          'Voulez-vous envoyer une alerte SOS à DREBA ?\n\nVous pouvez appeler la police directement avec le bouton "Police".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Envoyer SOS'),
          ),
        ],
      ),
    );
    if (ok == true && mounted && _booking != null) {
      try {
        // Obtenir position actuelle
        final position = await LocationService.getCurrentPosition();
        if (position == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'obtenir votre position'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
          return;
        }

        // Obtenir clientId depuis booking ou session
        String? clientId = _booking?.clientId;
        if (clientId == null || clientId.isEmpty) {
          // Essayer depuis le téléphone en session
          final phoneE164 = await SessionService.getClientPhoneE164();
          if (phoneE164 != null) {
            // Chercher client par téléphone
            final clients = await FirebaseFirestore.instance
                .collection('clients')
                .where('phone', isEqualTo: phoneE164)
                .limit(1)
                .get();
            if (clients.docs.isNotEmpty) {
              clientId = clients.docs[0].id;
            }
          }
        }
        if (clientId == null || clientId.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'identifier le client'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
          return;
        }

        // Déclencher SOS via le service
        await _securityService.triggerSOS(
          bookingId: _booking!.bookingId ?? '',
          triggeredBy: 'client',
          actorId: clientId,
          clientId: clientId,
          driverId: _booking!.driverId,
          location: position,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('🚨 Alerte SOS envoyée à DREBA'),
              backgroundColor: AppTheme.errorRed,
              duration: Duration(seconds: 5),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: ${e.toString()}'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    }
  }

  Future<void> _callPoliceDirectly() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Appeler la police'),
        content: const Text('Voulez-vous appeler la police maintenant ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Appeler'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;
    final policeTel = Uri.parse('tel:17');
    if (await canLaunchUrl(policeTel)) {
      await launchUrl(policeTel);
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible d\'ouvrir l\'appel vers la police'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Future<void> _loadOutstandingPreview(String clientId) async {
    try {
      final total = await ClientOutstandingService.getOutstandingAmount(
        clientId,
      );
      final lines = await ClientOutstandingService.getPendingCharges(clientId);
      if (!_isDisposed && mounted) {
        setState(() {
          _outstandingTotal = total;
          _outstandingLines = lines;
        });
      }
    } catch (e) {
      debugPrint('ActiveRidePage _loadOutstandingPreview: $e');
    }
  }

  RideInvoice _previewInvoiceForEndOfRide() {
    final b = _booking!;
    final rideFare = _contractRideFare();
    final distKm = b.estimatedDistance != null
        ? (BookingEstimateHelper.distanceKmFromStored(b.estimatedDistance) ??
              0.0)
        : 0.0;
    return RideInvoice(
      bookingId: b.bookingId ?? widget.bookingId,
      clientId: b.clientId,
      baseFare: rideFare * 0.3,
      distanceKm: distKm,
      durationMinutes: 0,
      distanceAmount: rideFare * 0.7,
      durationAmount: 0,
      subtotal: rideFare,
      promoDiscount: 0,
      totalBeforeCommission: rideFare,
      commissionTotal: rideFare * 0.2,
      taxesAmount: rideFare * 0.05,
      drebaAmount: rideFare * 0.15,
      finalPrice: rideFare,
      rideFareAmount: rideFare,
      clientTotalCharged: rideFare + _outstandingTotal + (_tipAmount ?? 0),
      driverEarnings: rideFare * 0.8,
    );
  }

  void _onSharePosition() async {
    if (_booking == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Partager le lien de suivi'),
              onTap: () => Navigator.pop(ctx, 'link'),
            ),
            ListTile(
              leading: const Icon(Icons.sms_outlined),
              title: const Text('Prévenir un contact par SMS'),
              onTap: () => Navigator.pop(ctx, 'sms'),
            ),
            ListTile(
              leading: const Icon(Icons.chat),
              title: const Text('Prévenir un contact par WhatsApp'),
              onTap: () => Navigator.pop(ctx, 'whatsapp'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'sms' || choice == 'whatsapp') {
      await _shareWithContact(channel: choice!);
    } else {
      await _shareRideLink();
    }
  }

  Future<void> _shareRideLink() async {
    if (_booking == null) return;

    try {
      // Obtenir position actuelle
      final position = await LocationService.getCurrentPosition();
      if (position == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'obtenir votre position')),
        );
        return;
      }

      // Obtenir clientId depuis booking ou session
      String? clientId = _booking?.clientId;
      if (clientId == null || clientId.isEmpty) {
        // Essayer depuis le téléphone en session
        final phoneE164 = await SessionService.getClientPhoneE164();
        if (phoneE164 != null) {
          // Chercher client par téléphone
          final clients = await FirebaseFirestore.instance
              .collection('clients')
              .where('phone', isEqualTo: phoneE164)
              .limit(1)
              .get();
          if (clients.docs.isNotEmpty) {
            clientId = clients.docs[0].id;
          }
        }
      }
      if (clientId == null || clientId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'identifier le client')),
        );
        return;
      }

      // Créer partage via service (sans contacts pour l'instant, juste générer code)
      final shareResult = await _rideSharingService.createRideShare(
        bookingId: _booking!.bookingId ?? '',
        clientId: clientId,
        contacts: [], // Contacts optionnels, peut être ajouté plus tard
      );
      final shareCode =
          shareResult['shareCode'] as String? ??
          shareResult['shareId'] as String? ??
          '';

      // Partager code, lien « Suivre ma course » et URL carte
      final pickup = _getPickupLatLng();
      final dest = _getDestLatLng();
      final url = dest != null
          ? 'https://www.google.com/maps/dir/?api=1&destination=${dest.latitude},${dest.longitude}'
          : (pickup != null
                ? 'https://www.google.com/maps?q=${pickup.latitude},${pickup.longitude}'
                : 'https://www.google.com/maps?q=${position.latitude},${position.longitude}');
      final trackDeepLink = DeepLinkService.getTrackDeepLink(
        bookingId: _booking!.bookingId ?? '',
        shareCode: shareCode,
      );

      await Share.share(
        '🚗 Ma course DREBA\n\n'
        'Code de suivi: $shareCode\n'
        'Suivre en direct (app Dréba): $trackDeepLink\n'
        'Position: $url\n\n'
        'Ouvrez le lien ou entrez le code dans Dréba pour suivre la course en temps réel.',
        subject: 'Suivi course DREBA',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Position partagée - Code: $shareCode'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur partage: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _shareWithContact({required String channel}) async {
    if (_booking == null) return;
    try {
      if (!await FlutterContacts.requestPermission(readonly: true)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Autorisez l\'accès aux contacts')),
          );
        }
        return;
      }
      final contacts = await FlutterContacts.getContacts(withProperties: true);
      if (!mounted || contacts.isEmpty) return;
      final picked = await showModalBottomSheet<Contact>(
        context: context,
        builder: (ctx) => ListView.builder(
          itemCount: contacts.length.clamp(0, 80),
          itemBuilder: (context, i) {
            final c = contacts[i];
            final phone = c.phones.isNotEmpty ? c.phones.first.number : '';
            return ListTile(
              title: Text(c.displayName),
              subtitle: Text(phone),
              onTap: () => Navigator.pop(ctx, c),
            );
          },
        ),
      );
      if (picked == null || picked.phones.isEmpty) return;

      String? clientId = _booking?.clientId;
      if (clientId == null || clientId.isEmpty) {
        clientId = await SessionService.getClientId();
      }
      if (clientId == null || clientId.isEmpty) return;

      await _rideSharingService.createRideShare(
        bookingId: _booking!.bookingId ?? '',
        clientId: clientId,
        contacts: [
          {
            'name': picked.displayName,
            'phone': picked.phones.first.number,
            'channel': channel,
          },
        ],
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              channel == 'whatsapp' ? 'Ouverture WhatsApp…' : 'Ouverture SMS…',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    }
  }

  void _openLostItemSheet() {
    final booking = _booking;
    if (booking == null) return;
    if (booking.bookingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Référence de course introuvable'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    final rideName = RideLabelHelper.rideNameFromBooking(booking);

    final descriptionController = TextEditingController();
    final detailsController = TextEditingController();
    String category = 'Téléphone';
    String lastSeen = 'Pick-up';
    String contactPreference = 'App';
    bool sharePhone = true;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).padding.bottom + 20,
              ),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.grey300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text(
                      'Objet perdu',
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(ctx).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Signalez un objet oublié pendant votre course. '
                      'Notre équipe informera le chauffeur.',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: AppTheme.grey600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      rideName,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.grey500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: category,
                      decoration: const InputDecoration(
                        labelText: 'Catégorie',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Téléphone',
                          child: Text('Téléphone'),
                        ),
                        DropdownMenuItem(value: 'Sac', child: Text('Sac')),
                        DropdownMenuItem(
                          value: 'Documents',
                          child: Text('Documents'),
                        ),
                        DropdownMenuItem(
                          value: 'Vêtements',
                          child: Text('Vêtements'),
                        ),
                        DropdownMenuItem(value: 'Autre', child: Text('Autre')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setModalState(() => category = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: lastSeen,
                      decoration: const InputDecoration(
                        labelText: 'Dernier endroit',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Pick-up',
                          child: Text('Pick-up'),
                        ),
                        DropdownMenuItem(value: 'Arrêt', child: Text('Arrêt')),
                        DropdownMenuItem(
                          value: 'Destination',
                          child: Text('Destination'),
                        ),
                        DropdownMenuItem(
                          value: 'Véhicule',
                          child: Text('Dans le véhicule'),
                        ),
                        DropdownMenuItem(value: 'Autre', child: Text('Autre')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setModalState(() => lastSeen = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description de l\'objet',
                        hintText: 'Ex: iPhone noir, sac bleu...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Détails supplémentaires (optionnel)',
                        hintText: 'Contenu, marque, particularités...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: contactPreference,
                      decoration: const InputDecoration(
                        labelText: 'Préférence de contact',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'App',
                          child: Text('Dans l\'app'),
                        ),
                        DropdownMenuItem(value: 'Appel', child: Text('Appel')),
                        DropdownMenuItem(
                          value: 'WhatsApp',
                          child: Text('WhatsApp'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setModalState(() => contactPreference = value);
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Partager mon numéro avec le chauffeur',
                        style: GoogleFonts.poppins(fontSize: 13),
                      ),
                      value: sharePhone,
                      onChanged: (value) =>
                          setModalState(() => sharePhone = value),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSubmitting
                                ? null
                                : () => Navigator.pop(ctx),
                            child: const Text('Annuler'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final baseDescription =
                                        descriptionController.text.trim();
                                    final extraDetails = detailsController.text
                                        .trim();
                                    if (baseDescription.isEmpty) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Veuillez décrire l\'objet perdu',
                                          ),
                                          backgroundColor: AppTheme.errorRed,
                                        ),
                                      );
                                      return;
                                    }
                                    final description = extraDetails.isEmpty
                                        ? baseDescription
                                        : '$baseDescription\nDétails: $extraDetails';
                                    setModalState(() => isSubmitting = true);
                                    try {
                                      final clientPhone =
                                          await SessionService.getClientPhoneE164();
                                      final clientName =
                                          await SessionService.getClientName();
                                      if (clientPhone == null) {
                                        throw Exception(
                                          'Session client introuvable',
                                        );
                                      }
                                      final rideName =
                                          RideLabelHelper.rideNameFromBooking(
                                            booking,
                                          );
                                      final reportId = await _firestore
                                          .createLostItemReport(
                                            bookingId: booking.bookingId!,
                                            clientPhone: clientPhone,
                                            clientName:
                                                clientName ?? 'Client DREBA',
                                            driverId: booking.driverId,
                                            driverName: booking.driverName,
                                            driverPhone: booking.driverPhone,
                                            category: category,
                                            description: description,
                                            lastSeen: lastSeen,
                                            contactPreference:
                                                contactPreference,
                                            contactValue: sharePhone
                                                ? clientPhone
                                                : null,
                                            sharePhoneWithDriver: sharePhone,
                                            pickupAddress:
                                                booking.pickupAddress.isNotEmpty
                                                ? booking.pickupAddress
                                                : null,
                                            destinationAddress:
                                                booking.destinationAddress,
                                            rideDate:
                                                booking.createdAt ??
                                                booking.scheduledDateTime,
                                            rideLabel: rideName,
                                          );
                                      if (booking.driverId != null) {
                                        await _firestore.addDriverNotification(
                                          driverId: booking.driverId!,
                                          title: 'Objet perdu signalé',
                                          message:
                                              'Un client signale un objet perdu sur la course $rideName. Merci de l\'aider à le retrouver. Réf. $reportId',
                                          bookingId: booking.bookingId,
                                          type: 'lost_item',
                                          lostItemReportId: reportId,
                                        );
                                      }
                                      if (mounted) {
                                        Navigator.pop(ctx);
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Signalement envoyé. Réf: $reportId',
                                            ),
                                            backgroundColor:
                                                AppTheme.successGreen,
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Erreur: ${e.toString()}',
                                            ),
                                            backgroundColor: AppTheme.errorRed,
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setModalState(
                                          () => isSubmitting = false,
                                        );
                                      }
                                    }
                                  },
                            child: isSubmitting
                                ? SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onError,
                                    ),
                                  )
                                : const Text('Envoyer'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      descriptionController.dispose();
      detailsController.dispose();
    });
  }

  void _goBackToDashboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!mounted) return;
    final reset = DateTime.now().millisecondsSinceEpoch;
    context.go('/client-dashboard?tab=0&reset=$reset');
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

  double _estimateClientCancellationPenalty(Booking booking) {
    final acceptedAt = booking.commissionDeductedAt;
    if (acceptedAt == null) return 0.0;
    final rideStatus = booking.rideStatus;
    if (rideStatus == 'arrived' || rideStatus == 'driver_arrived') {
      return 300.0;
    }
    return 100.0;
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

    final result = await showCancelBookingDialog(context);
    if (result.confirmed != true) return;

    if (!mounted) return;
    setState(() => _isCancelling = true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final penalty = _estimateClientCancellationPenalty(booking);
        await _firestore.cancelBooking(
          bookingId,
          cancelReason: result.reason,
          cancelReasonCustom: result.reasonCustom,
          cancelledBy: 'client',
        );
        if (!mounted) return;
        final penaltyText = penalty <= 0
            ? 'Aucune pénalité appliquée.'
            : 'Pénalité appliquée: ${penalty.toStringAsFixed(0)} FCFA.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Course annulée. $penaltyText'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        if (mounted) _goBackToDashboard();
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
    });
  }

  Future<void> _showRatingIfNeeded() async {
    final bookingId = widget.bookingId;
    final alreadyRated = await _firestore.hasRideRating(bookingId);
    if (!mounted || alreadyRated) {
      if (mounted) _goBackToDashboard();
      return;
    }
    final result = await showRateRideDialog(context);
    if (!mounted) return;
    if (result != null && _booking != null) {
      final driverId = _booking!.driverId ?? '';
      final clientId = _booking!.clientId ?? '';
      final clientPhone = _booking!.clientPhone ?? '';
      await _firestore.saveRideRating(
        bookingId: bookingId,
        driverId: driverId,
        clientId: clientId,
        clientPhone: clientPhone,
        stars: result.stars,
        comment: result.comment,
      );
      if (result.stars <= 2 && driverId.isNotEmpty && clientId.isNotEmpty) {
        final report = await showReportDriverDialog(context);
        if (report != null && mounted) {
          await _firestore.reportDriver(
            driverId: driverId,
            clientId: clientId,
            bookingId: bookingId,
            reason: report.reason,
            comment: report.comment,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Signalement envoyé. Merci pour votre retour.'),
                backgroundColor: AppTheme.primaryGreen,
              ),
            );
          }
        }
      }
    }
    if (mounted) _goBackToDashboard();
  }

  Future<void> _completeRide() async {
    if (_booking == null || _isCompleting) return;
    if (_booking!.status == 'completed' || _booking!.status == 'completing') {
      return;
    }

    setState(() => _isCompleting = true);
    await Future<void>.value();

    if (!mounted) return;

    final effectiveMethod =
        (_selectedPaymentMethodAtEnd ?? _booking!.paymentMethod ?? 'cash')
            .trim()
            .toLowerCase();
    final isNita = effectiveMethod == 'nita';
    final isAmana = effectiveMethod == 'amana';
    final isExternalPayment = effectiveMethod == 'cash' || isNita || isAmana;

    // Si paiement NITA ou AMANA, scanner le QR code du chauffeur si nécessaire
    String? qrCodeToUse;
    final paymentMethod = isNita ? 'nita' : (isAmana ? 'amana' : null);
    if (paymentMethod != null && _driverDetails != null) {
      final savedQrCode = paymentMethod == 'nita'
          ? _driverDetails!.nitaQrCode
          : _driverDetails!.amanaQrCode;

      if (savedQrCode != null && savedQrCode.isNotEmpty) {
        qrCodeToUse = savedQrCode;
      } else {
        final scannedQrCode = await _scanQrCode(paymentMethod);
        if (!mounted) {
          setState(() => _isCompleting = false);
          return;
        }
        if (scannedQrCode == null) {
          setState(() => _isCompleting = false);
          return;
        }
        qrCodeToUse = scannedQrCode;

        if (_driverDetails != null && _driverDetails!.driverId.isNotEmpty) {
          try {
            final updateData = <String, dynamic>{
              paymentMethod == 'nita' ? 'nitaQrCode' : 'amanaQrCode':
                  scannedQrCode,
            };
            await _firestore.updateDriver(_driverDetails!.driverId, updateData);
            if (mounted) await _loadDriverDetails(_driverDetails!.driverId);
          } catch (e) {
            debugPrint('Erreur sauvegarde QR code: $e');
          }
        }
      }
    }

    if (!mounted) return;
    final distKm = BookingEstimateHelper.distanceKmForCompletion(_booking!);
    final durMin = BookingEstimateHelper.durationMinutesForCompletion(
      _booking!,
    );

    RideCompletionResult result;
    try {
      result = await RideCompletionService.completeRide(
        bookingId: widget.bookingId,
        actualDistanceKm: distKm,
        actualDurationMinutes: durMin,
        tipAmount: _tipAmount,
        completedBy: 'client',
        qrCodeUsed: qrCodeToUse,
        clientSelectedPaymentMethod: effectiveMethod,
      );
    } catch (e) {
      debugPrint('ActiveRidePage _completeRide: $e');
      if (!mounted) return;
      setState(() => _isCompleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Impossible de finaliser la course. Vérifiez votre connexion et réessayez.',
          ),
          backgroundColor: AppTheme.errorRed,
          action: SnackBarAction(
            label: 'Réessayer',
            textColor: Colors.white,
            onPressed: () => _completeRide(),
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isCompleting = false);

    if (result.success) {
      if ((isNita || isAmana) && _driverDetails != null) {
        try {
          await PaymentService().handleMobilePayment(
            paymentMethod: isNita ? 'nita' : 'amana',
            driverPhone: _driverDetails!.phone,
            driverName: _driverDetails!.fullName,
            bookingId: widget.bookingId,
            amount: result.finalPrice,
            qrCode: qrCodeToUse, // Utiliser le QR code scanné ou enregistré
          );
        } catch (e) {
          debugPrint('Erreur ouverture application paiement: $e');
        }
      }
      if (!mounted) return;
      setState(() {
        _completedFinalPrice = result.finalPrice;
        _endOfRideStage = _EndOfRideStage.thanks;
        _externalPaymentPendingConfirmation = isExternalPayment;
      });
      AppAnalyticsService.logRideCompleted(bookingId: widget.bookingId);
      AppAnalyticsService.logPaymentCompleted(
        role: 'client',
        method: effectiveMethod,
        value: result.finalPrice,
      );
      AppAnalyticsService.logEndOfRideStep(
        step: 'thanks',
        bookingId: widget.bookingId,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isExternalPayment
                  ? 'Course terminée. Le paiement est en attente de confirmation chauffeur.'
                  : 'Paiement réussi. Merci pour votre trajet !',
            ),
            backgroundColor: isExternalPayment
                ? AppTheme.primaryOrange
                : AppTheme.successGreen,
          ),
        );
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error ?? 'Erreur'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        _blockRideExit();
        return false;
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Builder(
          builder: (context) {
            final booking = _booking;
            if (booking == null) {
              return const SkeletonPageLoading(
                message: 'Chargement de la course...',
              );
            }
            final rideStatus = booking.rideStatus ?? 'driver_approaching';
            if (_previousRideStatus == null) _previousRideStatus = rideStatus;

            if (BookingNavigationHelper.isPrePickupPhaseFromStatus(
              rideStatus,
            )) {
              return ClientDriverWaitingPage(
                bookingId: widget.bookingId,
                embeddedInUnifiedRide: true,
              );
            }

            if (rideStatus == 'driver_approaching' ||
                rideStatus == 'en_route' ||
                rideStatus == 'departed') {
              final driver = _getDriverLatLng();
              final pickup = _getPickupLatLng();
              final dest = _getDestLatLng();
              final canEta =
                  driver != null &&
                  ((rideStatus == 'driver_approaching' && pickup != null) ||
                      ((rideStatus == 'en_route' || rideStatus == 'departed') &&
                          dest != null));
              if (canEta && !_etaRefreshQueued) {
                _etaRefreshQueued = true;
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  _etaRefreshQueued = false;
                  await _refreshEtaFromApi(rideStatus);
                });
              }
            }
            if (booking.status == 'completed' ||
                booking.status == 'cancelled') {
              if (booking.status == 'completed' &&
                  _endOfRideStage == _EndOfRideStage.thanks) {
                return _buildCompletionSuccessStage();
              }
              if (!_ratingDialogShown && booking.status == 'completed') {
                _ratingDialogShown = true;
                _showRatingIfNeeded();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Course terminée. Merci !'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                });
              } else {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!_isDisposed && mounted) _goBackToDashboard();
                });
              }
              return const Center(child: CircularProgressIndicator());
            }

            final showEndOfRide = rideStatus == 'arrived_destination';
            if (showEndOfRide && _endOfRideStage == _EndOfRideStage.summary) {
              return _buildArrivedDestinationSummary();
            }
            if (showEndOfRide && _endOfRideStage == _EndOfRideStage.thanks) {
              return _buildCompletionSuccessStage();
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(child: RepaintBoundary(child: _buildMap())),
                SafeArea(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: _topPanelCollapsed
                            ? _buildCollapsedTopBar(rideStatus)
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ConnectivityBanner(),
                                  if (_driverCardVisible &&
                                      (booking.driverId != null ||
                                          booking.driverName != null))
                                    _buildDriverCard()
                                  else
                                    _buildCompactHeader(),
                                  const SizedBox(height: 8),
                                  _buildStatusCard(rideStatus),
                                ],
                              ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: RepaintBoundary(
                          child: SafeArea(
                            top: false,
                            child: _bottomPanelCollapsed
                                ? _buildCollapsedBottomBar(showEndOfRide)
                                : showEndOfRide
                                ? _buildEndOfRidePanel()
                                : _buildSafetyPanel(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMap() {
    final pickup = _getPickupLatLng();
    final dest = _getDestLatLng();
    final driver = _getDriverLatLng();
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
          anchor: const Offset(0.5, 0.5),
          rotation: _driverHeadingFromBooking(),
          zIndex: 5,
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
          zIndex: 4,
        ),
      );
    }

    List<Polyline>? polylines;
    final storedCoords = _booking?.routeCoordinates;
    if (pickup != null &&
        dest != null &&
        storedCoords != null &&
        storedCoords.length >= 3) {
      final coords = storedCoords.map((c) => LatLng(c[0], c[1])).toList();
      polylines = [
        Polyline(
          polylineId: const PolylineId('active-route'),
          points: coords,
          width: 4,
          color: AppTheme.primaryOrange,
          geodesic: true,
        ),
      ];
    }

    return ModernMapWidget(
      pickupLocation: pickup ?? driver,
      destinationLocation: dest ?? pickup,
      polylines: polylines,
      routePointsForAnimation: polylines == null ? _tripRoutePoints : null,
      customMarkers: markers.isNotEmpty ? markers : null,
    );
  }

  /// Barre minimale quand le panneau haut est rétracté — tap pour développer.
  Widget _buildCollapsedTopBar(String rideStatus) {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: hp, vertical: 8),
        decoration: BoxDecoration(
          color: (isDark ? AppTheme.darkSurfaceContainer : Colors.white)
              .withOpacity(0.96),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.35 : 0.1),
              blurRadius: 20,
              offset: const Offset(0, 4),
              spreadRadius: -2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _topPanelCollapsed = false),
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: hp * 0.8,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Material(
                      color: (isDark ? AppTheme.grey800 : AppTheme.grey100)
                          .withOpacity(0.8),
                      borderRadius: BorderRadius.circular(14),
                      child: IconButton(
                        onPressed: () {
                          HapticFeedbackHelper.light();
                          _blockRideExit();
                        },
                        icon: const Icon(Icons.arrow_back_rounded, size: 22),
                        style: IconButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurface,
                          padding: const EdgeInsets.all(8),
                        ),
                      ),
                    ),
                    SizedBox(width: hp * 0.6),
                    Expanded(
                      child: Text(
                        _rideStatusLabel(rideStatus),
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.primaryOrange.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.expand_less_rounded,
                            size: 22,
                            color: AppTheme.primaryOrange,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Ouvrir',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Barre minimale quand le panneau bas est rétracté — tap pour développer.
  Widget _buildCollapsedBottomBar(bool showEndOfRide) {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: EdgeInsets.all(hp),
        decoration: BoxDecoration(
          color: (isDark ? AppTheme.darkSurfaceContainer : Colors.white)
              .withOpacity(0.96),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.35 : 0.1),
              blurRadius: 20,
              offset: const Offset(0, -4),
              spreadRadius: -2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _bottomPanelCollapsed = false),
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: hp * 1.5,
                  vertical: 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: (isDark ? AppTheme.grey600 : AppTheme.grey400),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.expand_less_rounded,
                          size: 24,
                          color: AppTheme.primaryOrange,
                        ),
                        SizedBox(width: hp * 0.5),
                        Text(
                          showEndOfRide
                              ? 'Fin de course'
                              : 'Sécurité et actions',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Barre compacte quand la carte chauffeur est fermée
  Widget _buildCompactHeader() {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final sp = ResponsiveHelper.spacing(context);
    final br = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: hp * 0.5),
      child: Row(
        children: [
          Material(
            color: (isDark ? AppTheme.grey800 : Colors.white).withOpacity(0.95),
            borderRadius: BorderRadius.circular(br + 2),
            child: IconButton(
              onPressed: () {
                HapticFeedbackHelper.light();
                _blockRideExit();
              },
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
          SizedBox(width: sp * 0.5),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _driverCardVisible = true),
                borderRadius: BorderRadius.circular(br + 4),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: hp,
                    vertical: sp * 1.5,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isDark ? AppTheme.darkSurfaceContainer : Colors.white)
                            .withOpacity(0.95),
                    borderRadius: BorderRadius.circular(br + 4),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.2 : 0.06),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppTheme.primaryOrange.withOpacity(
                          0.15,
                        ),
                        child: _driverDetails?.profilePhotoUrl != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: CachedNetworkImage(
                                  imageUrl: _driverDetails!.profilePhotoUrl!,
                                  fit: BoxFit.cover,
                                  width: 40,
                                  height: 40,
                                  placeholder: (_, __) => Icon(
                                    Icons.person_rounded,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  errorWidget: (_, __, ___) => Icon(
                                    Icons.person_rounded,
                                    color: AppTheme.primaryOrange,
                                  ),
                                ),
                              )
                            : Icon(
                                Icons.person_rounded,
                                color: AppTheme.primaryOrange,
                                size: iconSize + 2,
                              ),
                      ),
                      SizedBox(width: sp),
                      Expanded(
                        child: Text(
                          _booking?.driverName ?? 'Chauffeur',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize + 2,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(
                        Icons.expand_less_rounded,
                        color: AppTheme.primaryOrange,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: sp * 0.5),
          Material(
            color: (isDark ? AppTheme.grey800 : AppTheme.grey100).withOpacity(
              0.9,
            ),
            borderRadius: BorderRadius.circular(12),
            child: IconButton(
              onPressed: () => setState(() => _topPanelCollapsed = true),
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              tooltip: 'Masquer',
            ),
          ),
        ],
      ),
    );
  }

  /// Carte élégante : rectangle horizontal (avatar + note, nom, véhicule • plaque, bouton appel)
  Widget _buildDriverCard() {
    final driver = _driverDetails;
    final name = driver?.fullName ?? _booking?.driverName ?? 'Chauffeur';
    final vehicleParts = <String>[];
    if (driver != null && (driver.vehicleBrand ?? '').isNotEmpty) {
      vehicleParts.add((driver.vehicleBrand ?? '').toUpperCase());
    }
    if (driver != null && (driver.plate ?? '').isNotEmpty) {
      vehicleParts.add(driver.plate!);
    }
    final subtitle = vehicleParts.isEmpty ? null : vehicleParts.join(' • ');
    final subtitleHighlight = (driver?.plate ?? '').trim().isEmpty
        ? null
        : driver!.plate;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);

    return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hp * 0.5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Material(
                    color: (isDark ? AppTheme.grey800 : Colors.white)
                        .withOpacity(0.95),
                    borderRadius: BorderRadius.circular(14),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    child: IconButton(
                      onPressed: () {
                        HapticFeedbackHelper.light();
                        _blockRideExit();
                      },
                      icon: const Icon(Icons.arrow_back_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  _ModernPillButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    label: 'Masquer',
                    onTap: () {
                      HapticFeedbackHelper.light();
                      setState(() => _topPanelCollapsed = true);
                    },
                  ),
                ],
              ),
            ),
            RideContactCard(
              name: name,
              subtitle: subtitle,
              subtitleHighlight: subtitleHighlight,
              phone: null,
              avatarUrl: driver?.profilePhotoUrl,
              rating: _driverRating,
            ),
          ],
        )
        .animate()
        .fadeIn(duration: 280.ms)
        .slideY(begin: -0.08, end: 0, curve: Curves.easeOut, duration: 280.ms);
  }

  Widget _buildStatusCard(String rideStatus) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final br = ResponsiveHelper.borderRadius(context);
    final contentInset = hp * 0.5;
    final driverLatLng = _getDriverLatLng();
    final pickupLatLng = _getPickupLatLng();
    final destLatLng = _getDestLatLng();
    double? distanceMeters;
    String? etaLabel;
    if (driverLatLng != null) {
      if (rideStatus == 'driver_approaching' && pickupLatLng != null) {
        distanceMeters = RouteService.calculateDistance(
          driverLatLng.latitude,
          driverLatLng.longitude,
          pickupLatLng.latitude,
          pickupLatLng.longitude,
        );
        etaLabel = 'jusqu\'à vous';
      } else if ((rideStatus == 'en_route' ||
              rideStatus == 'departed' ||
              rideStatus == 'driver_arrived' ||
              rideStatus == 'arrived') &&
          destLatLng != null) {
        distanceMeters = RouteService.calculateDistance(
          driverLatLng.latitude,
          driverLatLng.longitude,
          destLatLng.latitude,
          destLatLng.longitude,
        );
        etaLabel = 'jusqu\'à la destination';
      }
    }
    final distanceKm = distanceMeters != null ? distanceMeters / 1000 : null;
    final etaMinFallback = distanceKm != null
        ? (distanceKm / 0.5).round().clamp(1, 999)
        : null;
    final displayKm = _etaApiKm ?? distanceKm;
    final displayEtaMin = _etaApiMinutes ?? etaMinFallback;
    String? distanceSubtitle;
    if (displayKm != null && etaLabel != null && displayEtaMin != null) {
      distanceSubtitle =
          'À ${displayKm.toStringAsFixed(1)} km • ${_etaApiMinutes != null ? '' : '~'}$displayEtaMin min $etaLabel';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_booking != null) ...[
          RideTimelineStepper(
            variant: RideTimelineVariant.client,
            bookingStatus: _booking!.status,
            rideStatus: rideStatus,
            compact: true,
          ),
          const SizedBox(height: 10),
        ],
        Padding(
          padding: EdgeInsets.symmetric(horizontal: contentInset),
          child: RidePhaseStatusBanner(
            rideStatus: rideStatus,
            forDriver: false,
            etaMinutes: displayEtaMin,
            distanceLabel: distanceSubtitle,
            compact: true,
          ),
        ),
        if (_booking != null) ...[
          const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: contentInset),
            child: ClientBookingFareDisplay(
              booking: _booking!,
              mainFontSize: 15,
            ),
          ),
        ],
        if (driverLatLng != null &&
            (pickupLatLng != null || destLatLng != null)) ...[
          const SizedBox(height: 12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: contentInset),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () =>
                    _openRideInMaps(rideStatus, pickupLatLng, destLatLng),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text(
                  'Ouvrir dans Maps',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? theme.colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.92,
                        )
                      : theme.colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.85,
                        ),
                  foregroundColor: theme.colorScheme.onSurface,
                  textStyle: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  minimumSize: const Size.fromHeight(36),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(br + 2),
                    side: BorderSide(
                      color: theme.colorScheme.outline.withValues(alpha: 0.24),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ).animate().fadeIn().slideY(begin: -0.2, end: 0, curve: Curves.easeOut);
  }

  Future<void> _openRideInMaps(
    String rideStatus,
    LatLng? pickup,
    LatLng? dest,
  ) async {
    LatLng? target;
    if (rideStatus == 'driver_approaching' && pickup != null) {
      target = pickup;
    } else if ((rideStatus == 'en_route' || rideStatus == 'departed') &&
        dest != null) {
      target = dest;
    } else if (pickup != null) {
      target = pickup;
    } else if (dest != null) {
      target = dest;
    }
    if (target == null) return;
    final url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${target.latitude},${target.longitude}&travelmode=driving',
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  String _driverName() {
    final driverName = _driverDetails?.fullName.trim();
    if (driverName != null && driverName.isNotEmpty) return driverName;
    final fallback = _booking?.driverName?.trim();
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return 'Votre chauffeur';
  }

  String _vehicleLabel() {
    final vehicleBrand = _driverDetails?.vehicleBrand?.trim();
    final plate = _driverDetails?.plate?.trim();
    final parts = <String>[];
    if (vehicleBrand != null && vehicleBrand.isNotEmpty) {
      parts.add(vehicleBrand);
    }
    if (plate != null && plate.isNotEmpty) parts.add(plate.toUpperCase());
    if (parts.isNotEmpty) return parts.join(' • ');
    return 'Véhicule en approche';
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

  Widget _buildSafetyPanel() {
    final booking = _booking;
    final penaltyPreview = booking == null
        ? 0.0
        : _estimateClientCancellationPenalty(booking);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final br = ResponsiveHelper.borderRadius(context);
    return Container(
      margin: EdgeInsets.all(hp),
      padding: EdgeInsets.all(hp * 1.2),
      decoration: BoxDecoration(
        color: (isDark ? AppTheme.darkSurfaceContainer : Colors.white)
            .withOpacity(0.98),
        borderRadius: BorderRadius.circular(br + 8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.35 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, -4),
            spreadRadius: -2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sécurité',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedbackHelper.light();
                    setState(() => _bottomPanelCollapsed = true);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Masquer',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              _safetyButton(
                icon: Icons.emergency_rounded,
                label: 'SOS',
                color: AppTheme.errorRed,
                onTap: _onSOS,
              ),
              _safetyButton(
                icon: Icons.local_police_rounded,
                label: 'Police',
                color: AppTheme.errorRed,
                onTap: _callPoliceDirectly,
              ),
              _safetyButton(
                icon: Icons.share_location_rounded,
                label: 'Partager',
                color: AppTheme.primaryOrange,
                onTap: _onSharePosition,
              ),
              _safetyButton(
                icon: Icons.inventory_2_rounded,
                label: 'Objet perdu',
                color: AppTheme.accentGold,
                onTap: _openLostItemSheet,
              ),
            ],
          ),
          const SizedBox(height: 12),
          RideChatButton(
            onTap: _openRideChat,
            unreadCount: _chatUnreadCount,
            label: 'Message au chauffeur',
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _isCancelling ? null : _cancelCurrentRide,
              icon: _isCancelling
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.errorRed,
                      ),
                    )
                  : const Icon(Icons.cancel_outlined, size: 20),
              label: Text(
                _isCancelling ? 'Annulation...' : 'Annuler la course',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.errorRed.withOpacity(0.12),
                foregroundColor: AppTheme.errorRed,
                disabledBackgroundColor: AppTheme.errorRed.withOpacity(0.06),
                disabledForegroundColor: AppTheme.errorRed.withOpacity(0.6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(br + 2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            penaltyPreview <= 0
                ? 'Annulation avant acceptation: aucune pénalité.'
                : penaltyPreview == 300
                ? 'Pénalité appliquée après arrivée du chauffeur: 300 FCFA.'
                : 'Pénalité d\'annulation après acceptation: 100 FCFA.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 12, color: AppTheme.grey600),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: 0.2, end: 0, curve: Curves.easeOut);
  }

  double _driverHeadingFromBooking() {
    final heading = _booking?.driverLocation?['heading'];
    final headingValue = heading is num
        ? heading.toDouble()
        : double.tryParse(heading?.toString() ?? '');
    if (headingValue == null || headingValue.isNaN) return 0;
    if (headingValue < 0 || headingValue > 360) return 0;
    return headingValue;
  }

  Widget _safetyButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(20);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        splashColor: color.withValues(alpha: 0.14),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              constraints: const BoxConstraints(minWidth: 126),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    color.withValues(alpha: isDark ? 0.30 : 0.18),
                    AppTheme.primaryOrange.withValues(
                      alpha: isDark ? 0.22 : 0.12,
                    ),
                    Colors.white.withValues(alpha: isDark ? 0.08 : 0.36),
                  ],
                ),
                borderRadius: borderRadius,
                border: Border.all(
                  color: color.withValues(alpha: isDark ? 0.52 : 0.34),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: isDark ? 0.22 : 0.14),
                    blurRadius: 16,
                    spreadRadius: 0.2,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.14 : 0.44,
                      ),
                      border: Border.all(
                        color: color.withValues(alpha: isDark ? 0.55 : 0.30),
                      ),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEndOfRideStepIndicator({required int activeStep}) {
    const labels = ['Arrivée', 'Paiement', 'Merci'];
    return Row(
      children: List.generate(labels.length, (index) {
        final isActive = index == activeStep;
        final isDone = index < activeStep;
        final color = isActive || isDone
            ? AppTheme.primaryOrange
            : AppTheme.grey300;
        return Expanded(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: isActive ? 12 : 10,
                      height: isActive ? 12 : 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      labels[index],
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isActive
                            ? AppTheme.primaryOrange
                            : AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              if (index < labels.length - 1)
                Expanded(
                  child: Container(
                    height: 2,
                    margin: const EdgeInsets.only(bottom: 14),
                    color: index < activeStep
                        ? AppTheme.primaryOrange
                        : AppTheme.grey300,
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildEndOfRidePanel() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final br = ResponsiveHelper.borderRadius(context);
    return Container(
      margin: EdgeInsets.all(hp),
      padding: EdgeInsets.all(hp * 1.2),
      decoration: BoxDecoration(
        color: (isDark ? AppTheme.darkSurfaceContainer : Colors.white)
            .withOpacity(0.98),
        borderRadius: BorderRadius.circular(br + 8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.35 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, -4),
            spreadRadius: -2,
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Paiement',
                  style: GoogleFonts.poppins(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedbackHelper.light();
                      setState(() => _bottomPanelCollapsed = true);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: AppTheme.primaryOrange,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Masquer',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildEndOfRideStepIndicator(activeStep: 1),
            const SizedBox(height: 16),
            _buildLockedPriceAssuranceBanner(),
            if (_booking != null)
              RideInvoiceBreakdownWidget(
                invoice: _previewInvoiceForEndOfRide(),
                outstandingLines: _outstandingLines,
                outstandingTotal: _outstandingTotal,
                tipAmount: _tipAmount ?? 0,
              ),
            if (_outstandingTotal > 0 &&
                (_effectivePaymentMethod() == 'cash' ||
                    _effectivePaymentMethod() == 'nita' ||
                    _effectivePaymentMethod() == 'amana'))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Remettez au chauffeur le total indiqué (course + régularisation ${_outstandingTotal.toStringAsFixed(0)} F).',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppTheme.primaryOrange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'Mode de paiement en fin de course',
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Vous pouvez changer le mode de paiement ci-dessous avant de terminer.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _paymentChip(
                  'wallet',
                  'Portefeuille',
                  Icons.account_balance_wallet_rounded,
                ),
                _paymentChip('cash', 'Espèces', Icons.payments_rounded),
                _paymentChip('nita', 'NITA', Icons.qr_code_rounded),
                _paymentChip('amana', 'AMANA', Icons.qr_code_rounded),
              ],
            ),
            if (_effectivePaymentMethod().toLowerCase() == 'nita' ||
                _effectivePaymentMethod().toLowerCase() == 'amana')
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.accentGold.withOpacity(0.25),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.qr_code_scanner_rounded,
                        color: AppTheme.accentGold,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Vous devrez scanner le QR code ${_effectivePaymentMethod().toUpperCase()} du chauffeur pour effectuer le paiement',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Pourboire (optionnel)',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppTheme.accentGold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [0, 100, 200, 500].map((v) {
                final selected = _tipAmount == v.toDouble();
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        final nextTip = selected ? null : v.toDouble();
                        setState(() => _tipAmount = nextTip);
                        if (nextTip != null && nextTip > 0) {
                          AppAnalyticsService.logTipSelected(
                            amount: nextTip,
                            bookingId: widget.bookingId,
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.accentGold
                              : AppTheme.accentGold.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppTheme.accentGold
                                : AppTheme.accentGold.withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          v == 0 ? 'Aucun' : '$v FCFA',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected
                                ? Colors.white
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () =>
                  setState(() => _endOfRideStage = _EndOfRideStage.summary),
              child: const Text('Retour au résumé'),
            ),
            if (_isOffline)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Connexion requise pour terminer la course.',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: AppTheme.primaryOrange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            FilledButton(
              onPressed:
                  (_isCompleting ||
                      _isOffline ||
                      _booking?.status == 'completed' ||
                      _booking?.status == 'completing')
                  ? null
                  : _completeRide,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: _isCompleting
                  ? SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isOffline
                          ? 'Connexion requise'
                          : 'Payer · ${(_previewInvoiceForEndOfRide().clientTotalCharged ?? _previewInvoiceForEndOfRide().finalPrice).toStringAsFixed(0)} FCFA',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _openLostItemSheet,
              style: TextButton.styleFrom(foregroundColor: AppTheme.grey600),
              child: Text(
                'Signaler un objet perdu',
                style: GoogleFonts.poppins(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn().slideY(begin: 0.3, end: 0, curve: Curves.easeOut);
  }

  Widget _buildArrivedDestinationSummary() {
    final booking = _booking;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final price = _contractRideFare();
    final paymentLabel = _effectivePaymentMethod().toUpperCase();
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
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
                          .withValues(alpha: 0.9),
                    ],
                    stops: const [0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.72,
                ),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: cardBg.withValues(alpha: 0.98),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.32 : 0.14,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: _blockRideExit,
                              icon: const Icon(Icons.arrow_back),
                            ),
                            Expanded(
                              child: Text(
                                'Résumé de la course',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 48),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildEndOfRideStepIndicator(activeStep: 0),
                        const SizedBox(height: 12),
                        Text(
                          'Destination atteinte',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (booking != null) _buildLockedPriceAssuranceBanner(),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Détails du trajet',
                                    style: GoogleFonts.poppins(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryOrange.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'TERMINÉE',
                                      style: GoogleFonts.poppins(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${booking?.taxiCategory?.toUpperCase() ?? 'STANDARD'} • $paymentLabel',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppTheme.darkTextSecondary
                                      : AppTheme.grey600,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: _summaryStat(
                                      label: 'Distance',
                                      value: _estimatedDistanceLabel(),
                                    ),
                                  ),
                                  Expanded(
                                    child: _summaryStat(
                                      label: 'Time',
                                      value: _estimatedDurationLabel(),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Prix final',
                                    style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      color: AppTheme.grey600,
                                    ),
                                  ),
                                  Text(
                                    '${price.toStringAsFixed(0)} FCFA',
                                    style: GoogleFonts.poppins(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(28),
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  color: AppTheme.primaryOrange.withValues(
                                    alpha: 0.14,
                                  ),
                                  child:
                                      (_driverDetails?.profilePhotoUrl ?? '')
                                          .isNotEmpty
                                      ? CachedNetworkImage(
                                          imageUrl:
                                              _driverDetails!.profilePhotoUrl!,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, __, ___) =>
                                              const Icon(
                                                Icons.person,
                                                size: 28,
                                              ),
                                        )
                                      : const Icon(Icons.person, size: 28),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _driverName(),
                                      style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      _vehicleLabel(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        color: AppTheme.grey600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              RideChatButton(
                                onTap: _openRideChat,
                                unreadCount: _chatUnreadCount,
                                compact: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: () {
                            setState(
                              () => _endOfRideStage = _EndOfRideStage.payment,
                            );
                            AppAnalyticsService.logEndOfRideStep(
                              step: 'payment',
                              bookingId: widget.bookingId,
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: AppTheme.primaryBlack,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.payments),
                          label: const Text('Procéder au paiement'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryStat({required String label, required String value}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: AppTheme.grey500,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _estimatedDistanceLabel() {
    return BookingEstimateHelper.formatDistanceLabel(
      _booking?.estimatedDistance,
    );
  }

  String _estimatedDurationLabel() {
    return BookingEstimateHelper.formatDurationLabel(
      _booking?.estimatedDuration,
    );
  }

  Widget _buildCompletionSuccessStage() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final amount = _completedFinalPrice ?? _contractRideFare();
    final paymentLabel = _effectivePaymentMethod().toUpperCase();
    final isPendingExternal = _externalPaymentPendingConfirmation;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      'Confirmation',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _goBackToDashboard,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildEndOfRideStepIndicator(activeStep: 2),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPendingExternal
                        ? const Color(0x1AF59E0B)
                        : const Color(0x1A22C55E),
                  ),
                  child: Icon(
                    isPendingExternal
                        ? Icons.pending_actions_rounded
                        : Icons.check_circle,
                    color: isPendingExternal
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF22C55E),
                    size: 56,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isPendingExternal ? 'Paiement en attente' : 'Paiement réussi !',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                isPendingExternal
                    ? 'Le chauffeur confirmera la réception de votre paiement externe.'
                    : 'Votre transaction a été traitée avec succès.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Montant total',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppTheme.grey500,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${amount.toStringAsFixed(0)} FCFA',
                      style: GoogleFonts.poppins(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Mode de paiement',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppTheme.grey600,
                          ),
                        ),
                        Text(
                          paymentLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
                  ),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        width: 56,
                        height: 56,
                        color: AppTheme.primaryOrange.withValues(alpha: 0.14),
                        child:
                            (_driverDetails?.profilePhotoUrl ?? '').isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: _driverDetails!.profilePhotoUrl!,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    const Icon(Icons.person, size: 26),
                              )
                            : const Icon(Icons.person, size: 26),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _driverName(),
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _vehicleLabel(),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryOrange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        (_driverRating ?? 4.9).toStringAsFixed(1),
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Notez votre trajet avec ${_driverName()}',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    onPressed: () => setState(() => _rating = star),
                    icon: Icon(
                      (_rating ?? 0) >= star ? Icons.star : Icons.star_border,
                      color: AppTheme.primaryOrange,
                      size: 34,
                    ),
                  );
                }),
              ),
              const SizedBox(height: 4),
              Text(
                'Pourboire appliqué: ${(_tipAmount ?? 0).toStringAsFixed(0)} FCFA',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: AppTheme.grey600,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _successCommentController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Un commentaire sur votre trajet ?',
                  filled: true,
                  fillColor: isDark ? AppTheme.darkCard : AppTheme.grey50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _downloadRideReceipt,
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Télécharger le reçu PDF'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  AppAnalyticsService.logReferralPromptTapped(
                    source: 'ride_thanks',
                  );
                  context.push('/client-referral');
                },
                icon: const Icon(Icons.card_giftcard_outlined),
                label: const Text('Parrainer un ami et gagner'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryOrange,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saveRatingAndExit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: AppTheme.primaryBlack,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Retour à l’accueil'),
              ),
              TextButton(
                onPressed: _openLostItemSheet,
                child: const Text('Besoin d\'aide pour ce trajet ?'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadRideReceipt() async {
    final booking = _booking;
    if (booking == null) return;
    try {
      await RideReceiptExport.exportPdf(
        invoice: _previewInvoiceForEndOfRide(),
        pickupAddress: booking.pickupAddress,
        destinationAddress: booking.destinationAddress ?? '—',
        driverName: _driverName(),
        clientName: booking.clientName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impossible de générer le reçu : $e')),
      );
    }
  }

  Future<void> _saveRatingAndExit() async {
    final booking = _booking;
    if (booking != null && (_rating ?? 0) > 0) {
      try {
        final alreadyRated = await _firestore.hasRideRating(widget.bookingId);
        if (!alreadyRated) {
          await _firestore.saveRideRating(
            bookingId: widget.bookingId,
            driverId: booking.driverId ?? '',
            clientId: booking.clientId ?? '',
            clientPhone: booking.clientPhone ?? '',
            stars: _rating!,
            comment: _successCommentController.text.trim().isEmpty
                ? null
                : _successCommentController.text.trim(),
          );
          if (_rating! >= 4 &&
              (booking.driverId ?? '').isNotEmpty &&
              (booking.clientId ?? '').isNotEmpty) {
            await ClientFavoriteDriversService.addFavorite(
              clientId: booking.clientId!,
              driverId: booking.driverId!,
            );
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    _goBackToDashboard();
  }

  String _effectivePaymentMethod() {
    return _selectedPaymentMethodAtEnd ?? _booking?.paymentMethod ?? 'cash';
  }

  Widget _paymentChip(String value, String label, IconData icon) {
    final effective = _effectivePaymentMethod().trim().toLowerCase();
    final selected = effective == value.toLowerCase();
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _selectedPaymentMethodAtEnd = value),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primaryOrange
                : AppTheme.primaryOrange.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppTheme.primaryOrange
                  : AppTheme.primaryOrange.withOpacity(0.25),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? Colors.white : AppTheme.primaryOrange,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton pill moderne pour actions secondaires (ex. Masquer).
class _ModernPillButton extends StatelessWidget {
  const _ModernPillButton({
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
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: AppTheme.primaryOrange.withOpacity(isDark ? 0.15 : 0.1),
            borderRadius: radius,
            border: Border.all(
              color: AppTheme.primaryOrange.withOpacity(0.25),
              width: 1,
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
                  fontSize: 13,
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
